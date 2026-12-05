import 'dart:async';

import 'package:flutter/material.dart';

import 'maps/address_service.dart';
import 'maps/geo_coordinate.dart';
import 'maps/geo_math.dart';
import 'maps/location_service.dart';
import 'maps/map_credits.dart';
import 'maps/route_service.dart';
import 'maps/trip_selection.dart';
import 'maps/zamora_map.dart';
import 'trips/demo_trip.dart';
import 'trips/trip_panel.dart';

enum _Stage { selecting, reviewing, riding }

const _muted = Color(0xff52615a);

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.demoMode = false,
    this.pointPickerTitle,
    this.initialPoint,
    this.onOpenProfile,
    this.onDriverAccess,
    this.routeService,
    this.addressService,
    this.locationService,
  });

  final bool demoMode;
  final String? pointPickerTitle;
  final GeoCoordinate? initialPoint;
  final VoidCallback? onOpenProfile;

  /// Abre el acceso de taxistas desde el menú.
  final VoidCallback? onDriverAccess;
  final RouteService? routeService;
  final AddressService? addressService;
  final LocationService? locationService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _mapKey = GlobalKey<ZamoraMapState>();
  late TripSelection _selection = TripSelection(pickup: widget.initialPoint);
  late final RouteService _routes = widget.routeService ?? OsrmRouteService();
  late final AddressService _addressLookup =
      widget.addressService ?? NominatimAddressService();
  late final LocationService _location =
      widget.locationService ?? const DeviceLocationService();

  Map<GeoCoordinate, String> _addresses = const {};
  _Stage _stage = _Stage.selecting;
  RouteState _route = const RouteLoading();
  int _routeRequest = 0;
  DemoTripController? _trip;
  Type? _lastPhase;
  bool _locating = false;

  bool get _pickingOne => widget.pointPickerTitle != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPoint;
    if (initial != null) unawaited(_lookUpAddress(initial));
  }

  @override
  void dispose() {
    _trip?.dispose();
    super.dispose();
  }

  String _labelFor(GeoCoordinate point) => _addresses[point] ?? point.label;

  void _showMessage(String text, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
  }

  void _choose(GeoCoordinate point) {
    try {
      setState(() => _selection = _selection.choose(point));
      unawaited(_lookUpAddress(point));
    } on ArgumentError {
      _showMessage('Elige un punto dentro del área de prueba de Zamora.');
    }
  }

  /// One lookup per point the user chose; the service throttles and caches.
  Future<void> _lookUpAddress(GeoCoordinate point) async {
    if (_addresses.containsKey(point)) return;
    final address = await _addressLookup.addressFor(point);
    if (!mounted || address == null) return;
    setState(() => _addresses = {..._addresses, point: address});
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final here = await _location.currentPosition();
      // The fix can take seconds: ignore it if the user moved on.
      if (!mounted || _stage != _Stage.selecting) return;
      if (!isInZamoraPreview(here)) {
        final km = (distanceMeters(here, zamoraCenter) / 1000).round();
        _showMessage(
          'Estás a unos $km km de Zamora, fuera del área de prueba. '
          'Elige el punto en el mapa.',
        );
        return;
      }
      _choose(here);
      _mapKey.currentState?.focusOn(here);
    } on LocationUnavailable catch (error) {
      if (!mounted) return;
      _showMessage(
        error.message,
        action:
            error.canOpenSettings
                ? SnackBarAction(
                  label: 'Ajustes',
                  onPressed: () => unawaited(_location.openSettings()),
                )
                : null,
      );
    } on Exception {
      // Permission prompts or platform errors not mapped by the service.
      if (mounted) _showMessage('No se pudo obtener tu ubicación.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _continue() {
    if (_pickingOne) {
      Navigator.pop(context, _selection.pickup);
    } else if (!_selection.canRequest) {
      return;
    } else if (_selection.destination == null) {
      // The main action: ask for a taxi. The destination can be told
      // to the driver.
      _startTrip(null);
    } else {
      setState(() => _stage = _Stage.reviewing);
      unawaited(_loadRoute());
    }
  }

  Future<void> _loadRoute() async {
    final pickup = _selection.pickup;
    final destination = _selection.destination;
    if (pickup == null || destination == null) return;
    final request = ++_routeRequest;
    setState(() => _route = const RouteLoading());
    try {
      final route = await _routes.drivingRoute(pickup, destination);
      if (!mounted || request != _routeRequest) return;
      setState(() => _route = RouteReady(route));
      _mapKey.currentState?.showAll(route.path);
    } on RouteUnavailable {
      if (!mounted || request != _routeRequest) return;
      setState(
        () =>
            _route = const RouteFailed(
              'No se pudo calcular la ruta por calles. Revisa tu conexión.',
            ),
      );
    }
  }

  void _editPoints() {
    _routeRequest++;
    setState(() => _stage = _Stage.selecting);
  }

  void _requestTrip() {
    final route = _route;
    if (route is RouteReady) _startTrip(route.route);
  }

  void _startTrip(TripRoute? tripRoute) {
    final pickup = _selection.pickup;
    if (pickup == null) return;
    final trip = DemoTripController(
      pickup: pickup,
      tripRoute: tripRoute,
      routes: _routes,
    )..addListener(_onTripChanged);
    setState(() {
      _trip = trip;
      _lastPhase = null;
      _stage = _Stage.riding;
    });
    trip.start();
  }

  void _onTripChanged() {
    final trip = _trip;
    if (!mounted || trip == null) return;
    final phase = trip.phase;
    // While the taxi moves the map follows it; frame the key moments.
    if (phase.runtimeType != _lastPhase) {
      _lastPhase = phase.runtimeType;
      final map = _mapKey.currentState;
      final pickup = _selection.pickup;
      final destination = _selection.destination;
      if (phase is DriverArrived && pickup != null) {
        map?.focusOn(pickup);
      } else if (phase is TripFinished && destination != null) {
        map?.focusOn(destination);
      }
    }
    setState(() {});
  }

  void _finishTrip() {
    _trip?.dispose();
    _routeRequest++;
    setState(() {
      _trip = null;
      _selection = const TripSelection();
      _stage = _Stage.selecting;
    });
    _mapKey.currentState?.recenter();
  }

  void _handleBack() {
    switch (_stage) {
      case _Stage.reviewing:
        _editPoints();
      case _Stage.riding:
        final phase = _trip?.phase;
        if (phase == null ||
            phase is TripFinished ||
            phase is TripCancelled ||
            phase is TripFailed) {
          _finishTrip();
        } else if (_trip!.canCancel) {
          _showMessage('Usa «Cancelar viaje» para salir de la simulación.');
        } else {
          _showMessage('El viaje simulado termina en unos segundos.');
        }
      case _Stage.selecting:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final trip = _trip;
    final phase = trip?.phase;
    final reviewRoute =
        _stage == _Stage.reviewing && route is RouteReady
            ? route.route.path
            : null;
    // Once the passenger is on board the pickup pin is no longer useful.
    final pickedUp = phase is OnTrip || phase is TripFinished;
    return PopScope(
      canPop: _stage == _Stage.selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xff1f252c),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ZamoraMap(
                      key: _mapKey,
                      pickup: pickedUp ? null : _selection.pickup,
                      destination: _selection.destination,
                      route: trip?.remainingRoute ?? reviewRoute,
                      routeStyle:
                          phase is DriverApproaching
                              ? RouteStyle.approach
                              : RouteStyle.trip,
                      vehicle: trip?.vehicle,
                      vehicleHeading: trip?.heading ?? 0,
                      pulseAt:
                          phase is SearchingDriver ? _selection.pickup : null,
                      followVehicle:
                          phase is DriverApproaching || phase is OnTrip,
                      interactive: _stage == _Stage.selecting,
                      onSelect: _choose,
                    ),
                  ),
                  _topBar(),
                ],
              ),
            ),
            _sheet(context),
          ],
        ),
      ),
    );
  }

  Widget _topBar() => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          if (_pickingOne) ...[
            IconButton.filledTonal(
              tooltip: 'Volver',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 12),
          ],
          const Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ztaxi',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                Text(
                  'Zamora, Ecuador',
                  style: TextStyle(fontSize: 13, color: Color(0xffe1e7e4)),
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Volver al centro de Zamora',
            onPressed: () => _mapKey.currentState?.recenter(),
            icon: const Icon(Icons.center_focus_strong),
          ),
          if (!_pickingOne)
            PopupMenuButton<String>(
              tooltip: 'Menú de Ztaxi',
              color: const Color(0xfff8faf8),
              iconColor: Colors.white,
              onSelected: (value) {
                if (value == 'profile') widget.onOpenProfile?.call();
                if (value == 'driver') widget.onDriverAccess?.call();
                if (value == 'credits') showMapCredits(context);
                if (value == 'exit') Navigator.pop(context);
              },
              itemBuilder:
                  (_) => [
                    if (widget.onOpenProfile != null)
                      const PopupMenuItem(
                        value: 'profile',
                        child: Text('Tu perfil'),
                      ),
                    if (widget.onDriverAccess != null &&
                        _stage == _Stage.selecting)
                      const PopupMenuItem(
                        value: 'driver',
                        child: Text('Ingresar como taxista'),
                      ),
                    const PopupMenuItem(
                      value: 'credits',
                      child: Text('Mapas y licencias'),
                    ),
                    if (widget.demoMode && _stage == _Stage.selecting)
                      const PopupMenuItem(
                        value: 'exit',
                        child: Text('Salir de la demo'),
                      ),
                  ],
            ),
        ],
      ),
    ),
  );

  Widget _sheet(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Color(0xfff8faf8),
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.60,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              switch (_stage) {
                _Stage.selecting => _selectionPanel(context),
                _Stage.reviewing => RouteReviewPanel(
                  pickupLabel: _labelFor(_selection.pickup!),
                  destinationLabel: _labelFor(_selection.destination!),
                  route: _route,
                  onRequest: _requestTrip,
                  onEdit: _editPoints,
                  onRetry: () => unawaited(_loadRoute()),
                ),
                _Stage.riding => ActiveTripPanel(
                  phase: _trip!.phase,
                  progress: _trip!.progress,
                  canCancel: _trip!.canCancel,
                  canFinish: _trip!.canFinish,
                  onFinish: () => _trip?.finish(),
                  onCancel: () => _trip?.cancel(),
                  onDone: _finishTrip,
                ),
              },
              const SizedBox(height: 8),
              Text(
                widget.demoMode
                    ? 'Modo demo · viajes simulados, sin cobros'
                    : 'Vista previa · viajes simulados, sin cobros',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _selectionPanel(BuildContext context) {
    final pickingPickup = _selection.target == SelectionTarget.pickup;
    final canContinue =
        _pickingOne ? _selection.pickup != null : _selection.canRequest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.pointPickerTitle ??
              (pickingPickup ? '¿Dónde te recogemos?' : '¿A dónde vas?'),
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          pickingPickup || _pickingOne
              ? 'Toca un punto en el mapa o usa tu ubicación.'
              : 'Opcional: toca el mapa o díselo al conductor.',
          style: const TextStyle(color: _muted),
        ),
        const SizedBox(height: 14),
        _pointRow(
          'Recogida',
          _selection.pickup,
          SelectionTarget.pickup,
          Icons.trip_origin,
        ),
        if (!_pickingOne) ...[
          const SizedBox(height: 4),
          _pointRow(
            'Destino (opcional)',
            _selection.destination,
            SelectionTarget.destination,
            Icons.location_on_outlined,
          ),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: _locating ? null : () => unawaited(_useMyLocation()),
              icon:
                  _locating
                      ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.my_location, size: 18),
              label: const Text('Usar mi ubicación'),
            ),
            TextButton.icon(
              onPressed: () => _mapKey.currentState?.selectCenter(),
              icon: const Icon(Icons.add_location_alt_outlined, size: 18),
              label: const Text('Usar el centro del mapa'),
            ),
          ],
        ),
        if (_selection.pickup != null &&
            _selection.pickup == _selection.destination)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'El destino debe ser diferente de la recogida.',
              style: TextStyle(color: Color(0xffa02a24)),
            ),
          ),
        FilledButton(
          onPressed: canContinue ? _continue : null,
          child: Text(
            _pickingOne
                ? 'Guardar ubicación'
                : _selection.destination == null
                ? 'Pedir Ztaxi'
                : 'Ver ruta y pedir',
          ),
        ),
      ],
    );
  }

  Widget _pointRow(
    String title,
    GeoCoordinate? point,
    SelectionTarget target,
    IconData icon,
  ) {
    final active = _selection.target == target;
    return Material(
      color: active ? const Color(0xffe6eee9) : const Color(0xfff0f3f0),
      borderRadius: BorderRadius.circular(12),
      child: ListTile(
        selected: active,
        selectedColor: const Color(0xff18372a),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(icon, size: 23),
        title: Text(title, style: const TextStyle(fontSize: 13)),
        subtitle: Text(
          point != null
              ? _labelFor(point)
              : target == SelectionTarget.destination
              ? 'Puedes decírselo al conductor'
              : 'Elige en el mapa',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        trailing:
            target == SelectionTarget.destination && point != null
                ? IconButton(
                  tooltip: 'Quitar destino',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed:
                      () => setState(
                        () => _selection = _selection.withoutDestination(),
                      ),
                )
                : Icon(
                  active
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                ),
        onTap: () => setState(() => _selection = _selection.selecting(target)),
      ),
    );
  }
}
