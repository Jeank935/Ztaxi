import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../maps/map_credits.dart';
import '../maps/zamora_map.dart';
import '../trips/trip.dart';
import '../ui/map_chrome.dart';
import '../ui/ztaxi_theme.dart';
import '../ui/ztaxi_widgets.dart';
import 'driver_panels.dart';
import 'driver_shift.dart';

/// Home of an approved driver: go online, take a nearby request and drive
/// the trip step by step.
class DriverHomeScreen extends StatefulWidget {
  const DriverHomeScreen({
    super.key,
    required this.shift,
    this.onSignOut,
    this.onOpenSettings,
    this.demoMode = false,
  });

  /// Owned by this screen, which disposes it.
  final DriverShift shift;
  final Future<void> Function()? onSignOut;

  /// Opens the phone's settings when location is blocked.
  final Future<void> Function()? onOpenSettings;
  final bool demoMode;

  @override
  State<DriverHomeScreen> createState() => _DriverHomeScreenState();
}

class _DriverHomeScreenState extends State<DriverHomeScreen> {
  final _mapKey = GlobalKey<ZamoraMapState>();
  final _alerted = <String>{};
  String? _framedRequest;
  TripStatus? _framedStatus;
  bool _framedSelf = false;

  DriverShift get _shift => widget.shift;

  @override
  void initState() {
    super.initState();
    _shift.addListener(_onShiftChanged);
    unawaited(_shift.resume());
  }

  @override
  void dispose() {
    _shift
      ..removeListener(_onShiftChanged)
      ..dispose();
    super.dispose();
  }

  void _onShiftChanged() {
    if (!mounted) return;
    _alertNewRequest();
    _frame();
    setState(() {});
  }

  void _alertNewRequest() {
    final first = _shift.requests.firstOrNull;
    if (first == null || _shift.trip != null) return;
    if (_alerted.add(first.trip.id)) unawaited(HapticFeedback.vibrate());
  }

  /// Frames what matters now; while driving, the map follows the taxi.
  void _frame() {
    final map = _mapKey.currentState;
    final position = _shift.position;
    final trip = _shift.trip;
    if (trip != null) {
      _framedRequest = null;
      if (trip.status != _framedStatus) {
        _framedStatus = trip.status;
        if (trip.status == TripStatus.arrived) map?.focusOn(trip.pickup);
      }
      return;
    }
    _framedStatus = null;
    final request = _shift.requests.firstOrNull;
    if (request != null && position != null) {
      if (request.trip.id != _framedRequest) {
        _framedRequest = request.trip.id;
        map?.showAll([position, request.trip.pickup]);
      }
      return;
    }
    _framedRequest = null;
    if (position != null && !_framedSelf) {
      _framedSelf = true;
      map?.focusOn(position);
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null) return;
    if (_shift.trip != null) {
      _showMessage('Termina tu viaje antes de cerrar sesión.');
      return;
    }
    await _shift.goOffline();
    await signOut();
  }

  void _recenter() {
    final position = _shift.position;
    final map = _mapKey.currentState;
    if (position != null) {
      map?.focusOn(position);
    } else {
      map?.recenter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = _shift.trip;
    final request = trip == null ? _shift.requests.firstOrNull : null;
    final showSelf = _shift.online || trip != null;
    final working = _shift.online || trip != null;
    return PopScope(
      canPop: !working,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _showMessage(
          trip != null
              ? 'Termina o cancela el viaje antes de salir.'
              : 'Desconéctate antes de salir de Ztaxi.',
        );
      },
      child: Scaffold(
        backgroundColor: ZColors.map,
        body: MapWithSheet(
          map: Stack(
            children: [
              Positioned.fill(
                child: ZamoraMap(
                  key: _mapKey,
                  pickup:
                      trip?.status == TripStatus.onBoard
                          ? null
                          : trip?.pickup ?? request?.trip.pickup,
                  destination: trip?.destination,
                  route: _shift.route,
                  routeStyle:
                      trip?.status == TripStatus.accepted
                          ? RouteStyle.approach
                          : RouteStyle.trip,
                  vehicle: showSelf ? _shift.position : null,
                  vehicleHeading: _shift.heading,
                  pulseAt: request?.trip.pickup,
                  followVehicle:
                      trip?.status == TripStatus.accepted ||
                      trip?.status == TripStatus.onBoard,
                  interactive: false,
                  onSelect: (_) {},
                  bottomInset: mapUnderSheet,
                ),
              ),
              _topBar(),
              Positioned(
                right: 16,
                bottom: mapUnderSheet + 16,
                child: MapButton(
                  icon: Icons.my_location_rounded,
                  tooltip: 'Centrar el mapa',
                  color: ZColors.taxi,
                  onPressed: _recenter,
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
    final (label, color) =
        _shift.trip != null
            ? ('En un viaje', ZColors.taxi)
            : _shift.online
            ? ('Conectado', ZColors.go)
            : ('Desconectado', ZColors.muted);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            MapGlass(
              circle: true,
              child: PopupMenuButton<String>(
                tooltip: 'Menú de Ztaxi',
                padding: const EdgeInsets.all(12),
                icon: const Icon(Icons.menu_rounded, color: ZColors.ink),
                position: PopupMenuPosition.under,
                onSelected: (value) {
                  if (value == 'credits') showMapCredits(context);
                  if (value == 'signOut') unawaited(_signOut());
                  if (value == 'exit') Navigator.maybePop(context);
                },
                itemBuilder:
                    (_) => [
                      const PopupMenuItem(
                        value: 'credits',
                        child: Text('Mapas y licencias'),
                      ),
                      if (widget.onSignOut != null)
                        const PopupMenuItem(
                          value: 'signOut',
                          child: Text('Cerrar sesión'),
                        ),
                      if (widget.demoMode)
                        const PopupMenuItem(
                          value: 'exit',
                          child: Text('Salir de la demo'),
                        ),
                    ],
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: MapPill(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusDot(color: color),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Taxista · $label',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context) {
    final trip = _shift.trip;
    final busy = _shift.busy;
    final notice = _shift.notice;
    final openSettings = widget.onOpenSettings;
    return MapSheet(
      child: KeyedSubtree(
        key: ValueKey((trip?.status, _shift.online)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (notice != null) ...[
              NoticeCard(
                text: notice,
                onClose: _shift.clearNotice,
                action:
                    _shift.canOpenSettings && openSettings != null
                        ? TextButton(
                          onPressed: () => unawaited(openSettings()),
                          child: const Text('Abrir Ajustes'),
                        )
                        : null,
              ),
              const SizedBox(height: 16),
            ],
            if (trip != null)
              DriverTripPanel(
                trip: trip,
                etaSeconds: _shift.etaSeconds,
                busy: busy,
                onArrived: () => unawaited(_shift.arrived()),
                onStart: () => unawaited(_shift.startRide()),
                onFinish: () => unawaited(_shift.finishRide()),
                onCancel: () => unawaited(_shift.cancelTrip()),
              )
            else if (_shift.online)
              WaitingPanel(
                requests: _shift.requests,
                busy: busy,
                onAccept: (id) => unawaited(_shift.accept(id)),
                onDismiss: _shift.dismiss,
                onDisconnect: () => unawaited(_shift.goOffline()),
              )
            else
              OfflinePanel(
                starting: _shift.starting,
                onConnect: () => unawaited(_shift.goOnline()),
              ),
            if (widget.demoMode) ...[
              const SizedBox(height: 12),
              const Text(
                'Modo demo · pedidos simulados, sin cobros',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: ZColors.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
