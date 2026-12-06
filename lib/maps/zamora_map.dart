import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import 'geo_coordinate.dart';
import 'geo_math.dart';
import 'map_icons.dart';

/// Colour of the drawn route: the trip itself or the taxi coming to you.
enum RouteStyle { trip, approach }

/// A taxi drawn on the map, such as one waiting for passengers.
@immutable
class TaxiMarker {
  const TaxiMarker({
    required this.id,
    required this.position,
    this.heading = 0,
  });

  final String id;
  final GeoCoordinate position;

  /// Compass heading, 0 = north.
  final double heading;

  @override
  bool operator ==(Object other) =>
      other is TaxiMarker &&
      other.id == id &&
      other.position == position &&
      other.heading == heading;

  @override
  int get hashCode => Object.hash(id, position, heading);
}

/// The renderer adapter. MapLibre types stay inside this widget.
class ZamoraMap extends StatefulWidget {
  const ZamoraMap({
    super.key,
    this.pickup,
    this.destination,
    this.route,
    this.routeStyle = RouteStyle.trip,
    this.vehicle,
    this.vehicleHeading = 0,
    this.taxis = const [],
    this.pulseAt,
    this.followVehicle = false,
    this.interactive = true,
    required this.onSelect,
    this.onMoveStarted,
    this.onCenterChosen,
    this.bottomInset = 0,
  });

  final GeoCoordinate? pickup;
  final GeoCoordinate? destination;

  /// Street route to draw. Never replaced by a straight line.
  final List<GeoCoordinate>? route;
  final RouteStyle routeStyle;

  /// The trip's taxi and its compass heading (0 = north).
  final GeoCoordinate? vehicle;
  final double vehicleHeading;

  /// Other taxis to show, drawn a little smaller than [vehicle].
  final List<TaxiMarker> taxis;

  /// Shows a pulsing ring here (e.g. while looking for a driver).
  final GeoCoordinate? pulseAt;

  /// Keeps the taxi and the route ahead of it in view.
  final bool followVehicle;

  /// When false, taps do not change the points (e.g. during a trip).
  final bool interactive;
  final ValueChanged<GeoCoordinate> onSelect;

  /// The person started dragging the map.
  final VoidCallback? onMoveStarted;

  /// The map stopped after the person dragged it: the new centre. Moves
  /// made by the app (recentre, framing a route) are not reported.
  final ValueChanged<GeoCoordinate>? onCenterChosen;

  /// Height of the map hidden under the sheet, kept clear for the credits.
  final double bottomInset;

  @override
  State<ZamoraMap> createState() => ZamoraMapState();
}

const _pointZoom = 16.0;
const _cityZoom = 14.5;
const _closeZoom = 16.5;
const _routePadding = 64.0;
const _smallSpanMeters = 250.0;
const _followInterval = Duration(milliseconds: 1500);
const _followAnimation = Duration(milliseconds: 1200);
const _pulsePeriodMs = 1400;
const _pulseTick = Duration(milliseconds: 50);

const _routeCasingColor = '#0b1a13';
const _tripRouteColor = '#5ee0a0';
const _approachRouteColor = '#ffc72c';
const _pulseColor = '#34c77b';
const _otherTaxiSize = 0.8;

class ZamoraMapState extends State<ZamoraMap> {
  late Future<String> _style = rootBundle.loadString(
    'assets/zamora-night.json',
  );
  MapLibreMapController? _controller;
  bool _ready = false;
  bool _disposed = false;
  String? _overlayError;
  Timer? _loadTimer;
  bool _loadTimedOut = false;
  int _generation = 0;
  double _pixelRatio = 1;

  // Overlay updates run one at a time; a queued sync reads the latest widget.
  Future<void> _pending = Future.value();
  bool _syncQueued = false;

  // What is drawn now, so each sync only touches what changed.
  bool _iconsReady = false;
  Symbol? _pickupSymbol;
  Symbol? _destinationSymbol;
  Symbol? _vehicleSymbol;
  GeoCoordinate? _drawnPickup;
  GeoCoordinate? _drawnDestination;
  GeoCoordinate? _drawnVehicle;
  double? _drawnHeading;
  final _taxiSymbols = <String, Symbol>{};
  final _drawnTaxis = <String, TaxiMarker>{};
  Line? _casing;
  Line? _routeLine;
  List<GeoCoordinate>? _drawnRoute;
  RouteStyle? _drawnRouteStyle;

  Circle? _pulse;
  Timer? _pulseTimer;
  bool _pulseBusy = false;
  DateTime _pulseStart = DateTime.now();
  DateTime? _lastFollow;

  // A finger is on the map, and the camera moved while it was: moves made
  // by the app (recentre, framing a route) are not the person choosing.
  bool _fingerDown = false;
  bool _movedByFinger = false;

  @override
  void initState() {
    super.initState();
    _watchLoad();
  }

  void _watchLoad() {
    _loadTimer?.cancel();
    _loadTimer = Timer(const Duration(seconds: 20), () {
      if (mounted && !_ready) setState(() => _loadTimedOut = true);
    });
  }

  /// Annotations belong to the style: after a (re)load nothing is drawn.
  void _forgetDrawn() {
    _iconsReady = false;
    _pickupSymbol = null;
    _destinationSymbol = null;
    _vehicleSymbol = null;
    _drawnPickup = null;
    _drawnDestination = null;
    _drawnVehicle = null;
    _drawnHeading = null;
    _taxiSymbols.clear();
    _drawnTaxis.clear();
    _casing = null;
    _routeLine = null;
    _drawnRoute = null;
    _drawnRouteStyle = null;
    _pulse = null;
  }

  void _retry() {
    setState(() {
      _generation++;
      _ready = false;
      _controller = null;
      _loadTimedOut = false;
      _overlayError = null;
      _forgetDrawn();
      _style = rootBundle.loadString('assets/zamora-night.json');
    });
    _watchLoad();
  }

  @override
  void didUpdateWidget(covariant ZamoraMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleSync();
    _updatePulse();
    _maybeFollow();
  }

  @override
  void dispose() {
    _disposed = true;
    _loadTimer?.cancel();
    _pulseTimer?.cancel();
    super.dispose();
  }

  void selectCenter() {
    final center = _controller?.cameraPosition?.target;
    if (!_ready || center == null) return;
    widget.onSelect(GeoCoordinate(center.latitude, center.longitude));
  }

  void recenter() =>
      _animate(CameraUpdate.newLatLngZoom(_latLng(zamoraCenter), _cityZoom));

  /// Moves [point] to the centre without changing the zoom.
  void panTo(GeoCoordinate point) =>
      _animate(CameraUpdate.newLatLng(_latLng(point)));

  void focusOn(GeoCoordinate point) =>
      _animate(CameraUpdate.newLatLngZoom(_latLng(point), _pointZoom));

  /// Frames all [points]; very small areas get a fixed close zoom.
  void showAll(List<GeoCoordinate> points, {Duration? duration}) {
    if (points.isEmpty) return;
    var south = points.first.latitude;
    var north = south;
    var west = points.first.longitude;
    var east = west;
    for (final point in points) {
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }
    final southWest = GeoCoordinate(south, west);
    final northEast = GeoCoordinate(north, east);
    if (distanceMeters(southWest, northEast) < _smallSpanMeters) {
      final center = GeoCoordinate((south + north) / 2, (west + east) / 2);
      _animate(
        CameraUpdate.newLatLngZoom(_latLng(center), _closeZoom),
        duration: duration,
      );
      return;
    }
    _animate(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: _latLng(southWest),
          northeast: _latLng(northEast),
        ),
        left: _routePadding,
        top: _routePadding * 2,
        right: _routePadding,
        bottom: _routePadding,
      ),
      duration: duration,
    );
  }

  void _animate(CameraUpdate update, {Duration? duration}) {
    final controller = _controller;
    if (!_ready || controller == null) return;
    unawaited(controller.animateCamera(update, duration: duration));
  }

  void _onCameraMove() {
    if (!_ready || !_fingerDown || _movedByFinger || !widget.interactive) {
      return;
    }
    _movedByFinger = true;
    widget.onMoveStarted?.call();
  }

  /// Also after a fling, which keeps moving once the finger is up.
  void _onCameraIdle() {
    final byFinger = _movedByFinger;
    _movedByFinger = false;
    final center = _controller?.cameraPosition?.target;
    if (!byFinger || center == null || _disposed) return;
    widget.onCenterChosen?.call(
      GeoCoordinate(center.latitude, center.longitude),
    );
  }

  void _maybeFollow() {
    final vehicle = widget.vehicle;
    if (!widget.followVehicle || vehicle == null) {
      _lastFollow = null;
      return;
    }
    final now = DateTime.now();
    final last = _lastFollow;
    if (last != null && now.difference(last) < _followInterval) return;
    _lastFollow = now;
    final route = widget.route;
    showAll(
      route != null && route.isNotEmpty ? route : [vehicle],
      duration: _followAnimation,
    );
  }

  static LatLng _latLng(GeoCoordinate point) =>
      LatLng(point.latitude, point.longitude);

  void _scheduleSync() {
    if (_syncQueued) return;
    _syncQueued = true;
    _pending = _pending.then((_) async {
      _syncQueued = false;
      await _syncSafely();
    });
  }

  Future<void> _syncSafely() async {
    final generation = _generation;
    final controller = _controller;
    if (_disposed || !_ready || controller == null) return;
    try {
      await _sync(controller, generation);
      if (mounted && _overlayError != null) {
        setState(() => _overlayError = null);
      }
    } on Exception {
      _reportOverlayError(generation);
    } catch (error, stack) {
      // Keep the queue alive (a failed future would skip later updates)
      // and report the error instead of swallowing it.
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
      _reportOverlayError(generation);
    }
  }

  bool _stale(int generation) => _disposed || generation != _generation;

  Future<void> _sync(MapLibreMapController controller, int generation) async {
    if (!_iconsReady) {
      final icons = await renderMapIcons(devicePixelRatio: _pixelRatio);
      for (final icon in icons.entries) {
        await controller.addImage(icon.key, icon.value);
        if (_stale(generation)) return;
      }
      await controller.setSymbolIconAllowOverlap(true);
      await controller.setSymbolIconIgnorePlacement(true);
      _iconsReady = true;
    }
    await _syncRoute(controller);
    if (_stale(generation)) return;

    // After each await, a reloaded style (new generation) has already
    // forgotten what was drawn: writing the old symbols back would break it.
    if (widget.pickup != _drawnPickup) {
      final pickup = widget.pickup;
      final symbol = await _syncSymbol(
        controller,
        _pickupSymbol,
        pickup,
        pickupIconName,
      );
      if (_stale(generation)) return;
      _pickupSymbol = symbol;
      _drawnPickup = pickup;
    }

    if (widget.destination != _drawnDestination) {
      final destination = widget.destination;
      final symbol = await _syncSymbol(
        controller,
        _destinationSymbol,
        destination,
        destinationIconName,
      );
      if (_stale(generation)) return;
      _destinationSymbol = symbol;
      _drawnDestination = destination;
    }

    if (widget.vehicle != _drawnVehicle ||
        widget.vehicleHeading != _drawnHeading) {
      final vehicle = widget.vehicle;
      final heading = widget.vehicleHeading;
      final symbol = await _syncSymbol(
        controller,
        _vehicleSymbol,
        vehicle,
        taxiIconName,
        rotate: heading,
      );
      if (_stale(generation)) return;
      _vehicleSymbol = symbol;
      _drawnVehicle = vehicle;
      _drawnHeading = heading;
    }
    await _syncTaxis(controller, generation);
  }

  Future<void> _syncTaxis(
    MapLibreMapController controller,
    int generation,
  ) async {
    final wanted = {for (final taxi in widget.taxis) taxi.id: taxi};
    final gone = [
      for (final entry in _taxiSymbols.entries)
        if (!wanted.containsKey(entry.key)) entry,
    ];
    if (gone.isNotEmpty) {
      await controller.removeSymbols([for (final entry in gone) entry.value]);
      if (_stale(generation)) return;
      for (final entry in gone) {
        _taxiSymbols.remove(entry.key);
        _drawnTaxis.remove(entry.key);
      }
    }
    for (final taxi in wanted.values) {
      if (_stale(generation)) return;
      if (_drawnTaxis[taxi.id] == taxi) continue;
      final symbol = await _syncSymbol(
        controller,
        _taxiSymbols[taxi.id],
        taxi.position,
        taxiIconName,
        rotate: taxi.heading,
        size: _otherTaxiSize,
      );
      if (_stale(generation)) return;
      if (symbol != null) _taxiSymbols[taxi.id] = symbol;
      _drawnTaxis[taxi.id] = taxi;
    }
  }

  Future<Symbol?> _syncSymbol(
    MapLibreMapController controller,
    Symbol? current,
    GeoCoordinate? target,
    String icon, {
    double rotate = 0,
    double size = 1,
  }) async {
    if (target == null) {
      if (current != null) await controller.removeSymbols([current]);
      return null;
    }
    final options = SymbolOptions(
      geometry: _latLng(target),
      iconImage: icon,
      iconSize: size,
      iconRotate: rotate,
    );
    if (current == null) return controller.addSymbol(options);
    await controller.updateSymbol(current, options);
    return current;
  }

  /// A dark casing under a bright line, updated in place as the taxi moves.
  Future<void> _syncRoute(MapLibreMapController controller) async {
    final route = widget.route;
    final style = widget.routeStyle;
    if (identical(route, _drawnRoute) && style == _drawnRouteStyle) return;

    final casing = _casing;
    final line = _routeLine;
    if (route == null || route.length < 2) {
      if (casing != null && line != null) {
        await controller.removeLines([casing, line]);
      }
      _casing = null;
      _routeLine = null;
    } else {
      final geometry = [for (final point in route) _latLng(point)];
      if (casing != null && line != null && style == _drawnRouteStyle) {
        await controller.updateLine(casing, LineOptions(geometry: geometry));
        await controller.updateLine(line, LineOptions(geometry: geometry));
      } else {
        if (casing != null && line != null) {
          await controller.removeLines([casing, line]);
        }
        _casing = await controller.addLine(
          LineOptions(
            geometry: geometry,
            lineColor: _routeCasingColor,
            lineWidth: 10,
            lineOpacity: 0.85,
            lineJoin: 'round',
          ),
        );
        _routeLine = await controller.addLine(
          LineOptions(
            geometry: geometry,
            lineColor:
                style == RouteStyle.trip
                    ? _tripRouteColor
                    : _approachRouteColor,
            lineWidth: 5.5,
            lineJoin: 'round',
          ),
        );
      }
    }
    _drawnRoute = route;
    _drawnRouteStyle = style;
  }

  void _updatePulse() {
    if (widget.pulseAt == null) {
      _stopPulse();
      return;
    }
    if (_pulseTimer != null) return;
    _pulseStart = DateTime.now();
    _pulseTimer = Timer.periodic(_pulseTick, (_) => unawaited(_tickPulse()));
  }

  /// Expanding, fading ring. Cosmetic: a skipped frame is simply redrawn.
  Future<void> _tickPulse() async {
    final controller = _controller;
    final at = widget.pulseAt;
    if (_pulseBusy || !_ready || !_iconsReady || controller == null) return;
    if (at == null) return;
    _pulseBusy = true;
    try {
      final elapsed = DateTime.now().difference(_pulseStart).inMilliseconds;
      final t = (elapsed % _pulsePeriodMs) / _pulsePeriodMs;
      final options = CircleOptions(
        geometry: _latLng(at),
        circleRadius: 12 + 34 * t,
        circleColor: _pulseColor,
        circleOpacity: 0.4 * (1 - t),
        circleStrokeWidth: 0,
      );
      final pulse = _pulse;
      if (pulse == null) {
        final created = await controller.addCircle(options);
        if (_pulseTimer == null) {
          await controller.removeCircles([created]);
        } else {
          _pulse = created;
        }
      } else {
        await controller.updateCircle(pulse, options);
      }
    } on Exception catch (error) {
      debugPrint('Ztaxi: pulse frame skipped: $error');
    } finally {
      _pulseBusy = false;
    }
  }

  void _stopPulse() {
    _pulseTimer?.cancel();
    _pulseTimer = null;
    final pulse = _pulse;
    final controller = _controller;
    _pulse = null;
    if (pulse == null || controller == null || !_ready) return;
    _pending = _pending.then((_) async {
      try {
        await controller.removeCircles([pulse]);
      } on Exception catch (error) {
        debugPrint('Ztaxi: could not remove pulse: $error');
      }
    });
  }

  void _reportOverlayError(int generation) {
    if (mounted && generation == _generation) {
      setState(
        () =>
            _overlayError =
                'No se pudo actualizar el mapa. Vuelve a tocar el mapa.',
      );
    }
  }

  void _handleTap(LatLng point) {
    if (!widget.interactive) return;
    widget.onSelect(GeoCoordinate(point.latitude, point.longitude));
  }

  @override
  Widget build(BuildContext context) {
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return FutureBuilder<String>(
      future: _style,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No se pudo abrir el mapa.'),
                TextButton(onPressed: _retry, child: const Text('Reintentar')),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return Stack(
          children: [
            Listener(
              onPointerDown: (_) => _fingerDown = true,
              onPointerUp: (_) => _fingerDown = false,
              onPointerCancel: (_) => _fingerDown = false,
              child: MapLibreMap(
                key: ValueKey(_generation),
                styleString: snapshot.data!,
                initialCameraPosition: CameraPosition(
                  target: _latLng(zamoraCenter),
                  zoom: _cityZoom,
                ),
                minMaxZoomPreference: const MinMaxZoomPreference(11, 19),
                cameraTargetBounds: CameraTargetBounds(
                  LatLngBounds(
                    southwest: const LatLng(-4.14, -79.02),
                    northeast: const LatLng(-4.00, -78.88),
                  ),
                ),
                trackCameraPosition: true,
                tiltGesturesEnabled: false,
                rotateGesturesEnabled: false,
                compassEnabled: false,
                // Routes at the bottom, the pulse above them, icons on top.
                annotationOrder: const [
                  AnnotationType.fill,
                  AnnotationType.line,
                  AnnotationType.circle,
                  AnnotationType.symbol,
                ],
                // Taps on icons or routes still choose a point on the map.
                annotationConsumeTapEvents: const [AnnotationType.fill],
                // The map viewport ends before the sheet: its attribution
                // remains accessible. Full notices are also in the app menu.
                attributionButtonPosition:
                    AttributionButtonPosition.bottomRight,
                attributionButtonMargins: math.Point(
                  12,
                  12 + widget.bottomInset,
                ),
                onMapCreated: (controller) => _controller = controller,
                onCameraMove: (_) => _onCameraMove(),
                onCameraIdle: _onCameraIdle,
                onStyleLoadedCallback: () {
                  if (!mounted) return;
                  _loadTimer?.cancel();
                  _forgetDrawn();
                  setState(() {
                    _ready = true;
                    _loadTimedOut = false;
                  });
                  _scheduleSync();
                },
                onMapClick: (_, point) => _handleTap(point),
                onMapLongClick: (_, point) => _handleTap(point),
              ),
            ),
            if (!_ready)
              Positioned(
                bottom: 48 + widget.bottomInset,
                left: 16,
                right: 16,
                child: Material(
                  color: const Color(0xff1a2128),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child:
                        _loadTimedOut
                            ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'El mapa tarda en cargar. Comprueba tu conexión.',
                                ),
                                TextButton(
                                  onPressed: _retry,
                                  child: const Text('Reintentar mapa'),
                                ),
                              ],
                            )
                            : const Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Text('Cargando mapa de Zamora…'),
                              ],
                            ),
                  ),
                ),
              ),
            if (_overlayError != null)
              Positioned(
                top: 120,
                left: 16,
                right: 16,
                child: Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_overlayError!),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
