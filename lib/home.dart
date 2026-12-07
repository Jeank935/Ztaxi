import 'dart:async';
import 'dart:developer';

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
import 'trips/live_trip_controller.dart';
import 'trips/nearby_taxis.dart';
import 'trips/trip.dart';
import 'trips/trip_format.dart';
import 'trips/trip_panel.dart';
import 'trips/trip_repository.dart';
import 'ui/map_chrome.dart';
import 'ui/ztaxi_theme.dart';
import 'ui/ztaxi_widgets.dart';

enum _Stage { selecting, reviewing, riding }

/// How often taxis that stopped reporting are taken off the map.
const _staleCheck = Duration(seconds: 30);

/// A failed taxis listener is opened again after this long.
const _taxisRetryDelay = Duration(seconds: 30);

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
    this.trips,
    this.nearbyTaxis,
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

  /// Real trips. Without it, trips are simulated on the phone.
  final PassengerTrips? trips;

  /// Taxis waiting for passengers. The demo shows a few fixed ones.
  final NearbyTaxisSource? nearbyTaxis;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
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
  TripController? _trip;
  Type? _lastPhase;
  bool _locating = false;
  bool _mapMoving = false;
  final _reference = TextEditingController();

  StreamSubscription<List<AvailableTaxi>>? _taxisSubscription;
  List<AvailableTaxi>? _taxis;
  Timer? _staleTimer;
  Timer? _taxisRetry;
  bool _appActive = true;
  String? _etaFor;
  int? _nearestEta;
  int _etaRequest = 0;

  bool get _pickingOne => widget.pointPickerTitle != null;
  bool get _live => widget.trips != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialPoint;
    if (initial != null) unawaited(_lookUpAddress(initial));
    WidgetsBinding.instance.addObserver(this);
    _syncTaxiWatch();
    if (widget.trips case final trips? when !_pickingOne) {
      unawaited(_resumeTrip(trips));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _trip?.dispose();
    _reference.dispose();
    _stopTaxis();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = switch (state) {
      AppLifecycleState.resumed || AppLifecycleState.inactive => true,
      _ => false,
    };
    _syncTaxiWatch();
  }

  NearbyTaxisSource? get _taxiSource =>
      _pickingOne
          ? null
          : widget.nearbyTaxis ??
              (widget.demoMode ? const DemoNearbyTaxis() : null);

  /// Taxis are watched only while they are on screen: every update of every
  /// taxi is a Firestore read for each passenger watching.
  bool get _wantsTaxis =>
      _appActive && (_trip == null || _trip?.phase is SearchingDriver);

  void _syncTaxiWatch() {
    final source = _taxiSource;
    if (source == null) return;
    if (!_wantsTaxis) {
      _stopTaxis();
      return;
    }
    if (_taxisSubscription != null || _taxisRetry != null) return;
    _taxisSubscription = source.watch().listen(
      (taxis) {
        if (!mounted) return;
        setState(() => _taxis = taxis);
        _updateNearestEta();
      },
      onError: (Object error) {
        // The map works without them; the line below the title hides. A
        // failed listener stops for good, so try again later.
        log('Nearby taxis failed: $error', name: 'ztaxi.trips');
        _taxisSubscription = null;
        if (mounted) setState(() => _taxis = null);
        _taxisRetry = Timer(_taxisRetryDelay, () {
          _taxisRetry = null;
          if (mounted) _syncTaxiWatch();
        });
      },
    );
    _staleTimer ??= Timer.periodic(_staleCheck, (_) {
      if (!mounted || _taxis == null) return;
      setState(() {});
      _updateNearestEta();
    });
  }

  void _stopTaxis() {
    unawaited(_taxisSubscription?.cancel());
    _taxisSubscription = null;
    _staleTimer?.cancel();
    _staleTimer = null;
    _taxisRetry?.cancel();
    _taxisRetry = null;
  }

  /// Taxis that reported recently; stale ones went offline.
  List<AvailableTaxi> get _freshTaxis =>
      freshTaxis(_taxis ?? const [], DateTime.now());

  /// Street time from the nearest waiting taxi to the pickup.
  void _updateNearestEta() {
    final pickup = _selection.pickup;
    final nearest = pickup == null ? null : nearestTaxi(_freshTaxis, pickup);
    if (pickup == null || nearest == null || _stage == _Stage.riding) {
      _etaFor = null;
      _etaRequest++;
      if (_nearestEta != null) setState(() => _nearestEta = null);
      return;
    }
    final key = '${nearest.id} ${nearest.position} $pickup';
    if (key == _etaFor) return;
    _etaFor = key;
    final request = ++_etaRequest;
    unawaited(() async {
      try {
        final route = await _routes.drivingRoute(nearest.position, pickup);
        if (!mounted || request != _etaRequest) return;
        setState(() => _nearestEta = route.durationSeconds);
      } on RouteUnavailable {
        if (mounted && request == _etaRequest) {
          setState(() => _nearestEta = null);
        }
      }
    }());
  }

  /// Shows the trip that was open when the app closed.
  Future<void> _resumeTrip(PassengerTrips trips) async {
    final Trip? open;
    try {
      open = await trips.activeTrip();
    } on TripException {
      return;
    }
    if (!mounted || open == null || _trip != null) return;
    final trip = LiveTripController.resume(
      trips: trips,
      routes: _routes,
      trip: open,
    )..addListener(_onTripChanged);
    setState(() {
      _selection = TripSelection(
        pickup: open?.pickup,
        destination: open?.destination,
      );
      _reference.text = open?.reference ?? '';
      _trip = trip;
      _lastPhase = null;
      _stage = _Stage.riding;
    });
    trip.start();
    _syncTaxiWatch();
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
      _updateNearestEta();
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
              'La ruta por calles no está disponible. Puedes pedir tu taxi.',
            ),
      );
    }
  }

  void _editPoints() {
    _routeRequest++;
    setState(() => _stage = _Stage.selecting);
  }

  void _requestTrip() {
    if (_stage != _Stage.reviewing) return;
    final route = _route;
    if (route is RouteLoading) return;
    _startTrip(route is RouteReady ? route.route : null);
  }

  void _startTrip(TripRoute? tripRoute) {
    final pickup = _selection.pickup;
    if (pickup == null) return;
    FocusScope.of(context).unfocus();
    final trips = widget.trips;
    final reference = _reference.text.trim();
    final TripController trip =
        trips == null
            ? DemoTripController(
              pickup: pickup,
              hasDestination: _selection.destination != null,
              tripRoute: tripRoute,
              routes: _routes,
            )
            : LiveTripController.request(
              trips: trips,
              routes: _routes,
              request: TripRequest(
                pickup: pickup,
                destination: _selection.destination,
                reference: reference.isEmpty ? null : reference,
              ),
            );
    trip.addListener(_onTripChanged);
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
    // A request can turn into the open trip the passenger already had
    // (e.g. one accepted while offline): show its points.
    if (trip is LiveTripController) {
      final current = trip.trip;
      if (current != null && current.pickup != _selection.pickup) {
        _selection = TripSelection(
          pickup: current.pickup,
          destination: current.destination,
        );
      }
    }
    // While the taxi moves the map follows it; frame the key moments.
    if (phase.runtimeType != _lastPhase) {
      _lastPhase = phase.runtimeType;
      _syncTaxiWatch();
      final map = _mapKey.currentState;
      final pickup = _selection.pickup;
      final destination = _selection.destination;
      final vehicle = trip.vehicle;
      if (phase is DriverApproaching && vehicle != null && pickup != null) {
        map?.showAll([vehicle, pickup]);
      } else if (phase is DriverArrived && pickup != null) {
        map?.focusOn(pickup);
      } else if (phase is TripFinished && destination != null) {
        map?.focusOn(destination);
      }
    }
    setState(() {});
  }

  void _finishTrip() {
    final phase = _trip?.phase;
    // When no taxi came, keep the points so asking again takes one tap.
    final retry =
        phase is TripFailed || (phase is TripCancelled && phase.byDriver);
    _trip?.dispose();
    _routeRequest++;
    setState(() {
      _trip = null;
      _stage = _Stage.selecting;
      if (!retry) {
        _selection = const TripSelection();
        _reference.clear();
      }
    });
    _syncTaxiWatch();
    _updateNearestEta();
    if (!retry) _mapKey.currentState?.recenter();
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
        } else if (!_live) {
          _showMessage(
            _trip?.canCancel ?? false
                ? 'Usa «Cancelar viaje» para salir de la simulación.'
                : _trip?.canFinish ?? false
                ? 'Toca «Llegué a mi destino» al terminar la simulación.'
                : 'El viaje simulado termina en unos segundos.',
          );
        } else if (_trip?.canCancel ?? false) {
          _showMessage('Usa «Cancelar viaje» si ya no necesitas el taxi.');
        } else {
          _showMessage('Toca «Llegué a mi destino» al terminar el viaje.');
        }
      case _Stage.selecting:
        break;
    }
  }

  void _onMoveStarted() {
    if (!_mapMoving) setState(() => _mapMoving = true);
  }

  /// The person dragged the map: the point under the pin is the new one.
  void _onCenterChosen(GeoCoordinate center) {
    setState(() => _mapMoving = false);
    if (_stage == _Stage.selecting) _choose(center);
  }

  /// A tap chooses that point and slides it under the pin.
  void _onTapMap(GeoCoordinate point) {
    if (_stage != _Stage.selecting) return;
    _choose(point);
    _mapKey.currentState?.panTo(point);
  }

  void _target(SelectionTarget target) {
    setState(() => _selection = _selection.selecting(target));
    final point =
        target == SelectionTarget.pickup
            ? _selection.pickup
            : _selection.destination;
    if (point != null) _mapKey.currentState?.panTo(point);
  }

  String get _pinLabel => switch (_selection.target) {
    SelectionTarget.pickup when _pickingOne =>
      _selection.pickup == null ? 'Mueve el mapa' : 'Este lugar',
    SelectionTarget.pickup =>
      _selection.pickup == null
          ? 'Mueve el mapa hasta tu punto'
          : 'Te recogemos aquí',
    SelectionTarget.destination =>
      _selection.destination == null
          ? 'Mueve el mapa hasta tu destino'
          : 'Vas aquí',
  };

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final trip = _trip;
    final phase = trip?.phase;
    final selecting = _stage == _Stage.selecting;
    final reviewRoute =
        _stage == _Stage.reviewing && route is RouteReady
            ? route.route.path
            : null;
    // Once the passenger is on board the pickup pin is no longer useful.
    final pickedUp = phase is OnTrip || phase is TripFinished;
    // Waiting taxis help until one is assigned.
    final showTaxis = trip == null || phase is SearchingDriver;
    // While choosing, the point being chosen is the pin in the centre.
    final pinOnPickup =
        selecting && _selection.target == SelectionTarget.pickup;
    final pinOnDestination =
        selecting && _selection.target == SelectionTarget.destination;
    return PopScope(
      canPop: selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: ZColors.map,
        body: MapWithSheet(
          map: Stack(
            children: [
              Positioned.fill(
                child: ZamoraMap(
                  key: _mapKey,
                  pickup: pickedUp || pinOnPickup ? null : _selection.pickup,
                  destination: pinOnDestination ? null : _selection.destination,
                  route: trip?.remainingRoute ?? reviewRoute,
                  routeStyle:
                      phase is DriverApproaching
                          ? RouteStyle.approach
                          : RouteStyle.trip,
                  vehicle: trip?.vehicle,
                  vehicleHeading: trip?.heading ?? 0,
                  taxis: [
                    if (showTaxis)
                      for (final taxi in _freshTaxis)
                        TaxiMarker(
                          id: taxi.id,
                          position: taxi.position,
                          heading: taxi.heading.toDouble(),
                        ),
                  ],
                  pulseAt: phase is SearchingDriver ? _selection.pickup : null,
                  followVehicle: phase is DriverApproaching || phase is OnTrip,
                  interactive: selecting,
                  onSelect: _onTapMap,
                  onMoveStarted: _onMoveStarted,
                  onCenterChosen: _onCenterChosen,
                  bottomInset: mapUnderSheet,
                ),
              ),
              if (selecting)
                Positioned.fill(
                  child: CenterPin(
                    label: _pinLabel,
                    lifted: _mapMoving,
                    destination: pinOnDestination,
                  ),
                ),
              _topBar(),
              Positioned(
                right: 16,
                bottom: mapUnderSheet + 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MapButton(
                      icon: Icons.zoom_out_map_rounded,
                      tooltip: 'Volver al centro de Zamora',
                      onPressed: () => _mapKey.currentState?.recenter(),
                    ),
                    if (selecting) ...[
                      const SizedBox(height: 12),
                      MapButton(
                        icon: Icons.my_location_rounded,
                        tooltip: 'Usar mi ubicación',
                        color: ZColors.taxi,
                        busy: _locating,
                        onPressed: () => unawaited(_useMyLocation()),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          sheet: _sheet(context),
        ),
      ),
    );
  }

  Widget _topBar() {
    final showTaxis = !_pickingOne && _taxis != null && _trip == null;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            if (_pickingOne)
              MapButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Volver',
                onPressed: () => Navigator.pop(context),
              )
            else
              _menuButton(),
            const SizedBox(width: 12),
            if (showTaxis)
              Flexible(child: _availabilityPill())
            else
              const Spacer(),
          ],
        ),
      ),
    );
  }

  Widget _menuButton() => MapGlass(
    circle: true,
    child: PopupMenuButton<String>(
      tooltip: 'Menú de Ztaxi',
      padding: const EdgeInsets.all(12),
      icon: const Icon(Icons.menu_rounded, color: ZColors.ink),
      position: PopupMenuPosition.under,
      onSelected: (value) {
        if (value == 'profile') widget.onOpenProfile?.call();
        if (value == 'driver') widget.onDriverAccess?.call();
        if (value == 'credits') showMapCredits(context);
        if (value == 'exit') Navigator.pop(context);
      },
      itemBuilder:
          (_) => [
            if (widget.onOpenProfile != null)
              const PopupMenuItem(value: 'profile', child: Text('Tu perfil')),
            if (widget.onDriverAccess != null && _stage == _Stage.selecting)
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
  );

  Widget _availabilityPill() {
    final count = _freshTaxis.length;
    final eta = _nearestEta;
    final text =
        count == 0
            ? 'Sin taxis conectados cerca'
            : [
              count == 1 ? '1 taxi cerca' : '$count taxis cerca',
              if (eta != null) 'llega en ${formatDuration(eta)}',
            ].join(' · ');
    return MapPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StatusDot(color: count == 0 ? ZColors.muted : ZColors.go),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: ZColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(BuildContext context) => MapSheet(
    maxHeight: 0.64,
    child: KeyedSubtree(
      key: ValueKey(_stage),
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
              driver: _trip!.driver,
              notice: _trip!.notice,
              simulated: !_live,
              canCancel: _trip!.canCancel,
              canFinish: _trip!.canFinish,
              onFinish: () => _trip?.finish(),
              onCancel: () => _trip?.cancel(),
              onDone: _finishTrip,
            ),
          },
          if (!_pickingOne) ...[
            const SizedBox(height: 12),
            Text(
              widget.demoMode
                  ? 'Modo demo · viajes simulados, sin cobros'
                  : _live
                  ? 'Pagas en efectivo la tarifa de siempre.'
                  : 'Vista previa · viajes simulados, sin cobros',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: ZColors.muted),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _selectionPanel(BuildContext context) {
    final pickingPickup = _selection.target == SelectionTarget.pickup;
    final pickup = _selection.pickup;
    final samePoints = pickup != null && pickup == _selection.destination;
    final String action;
    final VoidCallback? onAction;
    if (pickup == null) {
      // The pin already marks a point: one tap takes it.
      action = _pickingOne ? 'Elegir este punto' : 'Recogerme aquí';
      onAction = () => _mapKey.currentState?.selectCenter();
    } else {
      action =
          _pickingOne
              ? 'Guardar ubicación'
              : _selection.destination == null
              ? 'Pedir Ztaxi'
              : 'Ver ruta y pedir';
      onAction = samePoints ? null : _continue;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeading(
          widget.pointPickerTitle ??
              (pickingPickup ? '¿Dónde te recogemos?' : '¿A dónde vas?'),
          detail:
              pickingPickup || _pickingOne
                  ? 'Mueve el mapa hasta el punto exacto o usa tu ubicación.'
                  : 'Mueve el mapa hasta tu destino. Es opcional: también '
                      'puedes decírselo al taxista.',
        ),
        const SizedBox(height: 16),
        _stopsCard(),
        if (pickup != null && !_pickingOne) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _reference,
            maxLength: tripReferenceMaxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Referencia para el taxista (opcional)',
              hintText: 'Ej.: casa verde junto a la tienda',
              prefixIcon: Icon(Icons.chat_bubble_outline_rounded, size: 20),
              counterText: '',
            ),
          ),
        ],
        if (samePoints) ...[
          const SizedBox(height: 10),
          const Text(
            'El destino debe ser diferente de la recogida.',
            style: TextStyle(color: ZColors.danger),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onAction,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: Text(action, textAlign: TextAlign.center)),
              if (pickup != null && !_pickingOne) ...[
                const SizedBox(width: 10),
                const Icon(Icons.arrow_forward_rounded, size: 22),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Pickup and destination, like a ticket. Tapping one moves the pin to it.
  Widget _stopsCard() => DecoratedBox(
    decoration: BoxDecoration(
      color: ZColors.raised,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ZColors.line),
    ),
    child: Column(
      children: [
        _stopRow(SelectionTarget.pickup),
        if (!_pickingOne) ...[
          const Divider(height: 1, indent: 56),
          _stopRow(SelectionTarget.destination),
        ],
      ],
    ),
  );

  Widget _stopRow(SelectionTarget target) {
    final isPickup = target == SelectionTarget.pickup;
    final point = isPickup ? _selection.pickup : _selection.destination;
    final active = _selection.target == target;
    final title =
        isPickup ? (_pickingOne ? 'Lugar' : 'Recogida') : 'Destino (opcional)';
    final value =
        point != null
            ? _labelFor(point)
            : isPickup
            ? 'Mueve el mapa hasta tu punto'
            : '¿A dónde vas?';
    final radius =
        _pickingOne
            ? BorderRadius.circular(20)
            : isPickup
            ? const BorderRadius.vertical(top: Radius.circular(20))
            : const BorderRadius.vertical(bottom: Radius.circular(20));
    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active ? const Color(0xff212932) : Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () => _target(target),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
              child: Row(
                children: [
                  _StopMarker(destination: !isPickup, active: active),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: active ? ZColors.taxi : ZColors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight:
                                point != null
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                            color:
                                point != null
                                    ? ZColors.ink
                                    : const Color(0xffc3ccd4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isPickup && point != null)
                    IconButton(
                      tooltip: 'Quitar destino',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: ZColors.muted,
                      onPressed:
                          () => setState(
                            () => _selection = _selection.withoutDestination(),
                          ),
                    )
                  else if (!active)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(
                        Icons.edit_location_alt_outlined,
                        size: 20,
                        color: ZColors.muted,
                      ),
                    )
                  else
                    const SizedBox(width: 44),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Green ring for the pickup, coral square for the destination.
class _StopMarker extends StatelessWidget {
  const _StopMarker({required this.destination, required this.active});

  final bool destination;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final size = active ? 16.0 : 14.0;
    return SizedBox.square(
      dimension: 18,
      child: Center(
        child: Container(
          width: size,
          height: size,
          decoration:
              destination
                  ? BoxDecoration(
                    color: ZColors.destination,
                    borderRadius: BorderRadius.circular(4),
                  )
                  : BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: ZColors.go, width: 4),
                  ),
        ),
      ),
    );
  }
}
