import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../maps/geo_coordinate.dart';
import '../maps/geo_math.dart';
import '../maps/route_service.dart';

/// States of a simulated trip. Nothing here talks to a real driver.
sealed class TripPhase {
  const TripPhase();
}

final class SearchingDriver extends TripPhase {
  const SearchingDriver();
}

final class DriverApproaching extends TripPhase {
  const DriverApproaching({required this.etaSeconds});

  /// Based on the real street route; the animation itself is sped up.
  final int etaSeconds;
}

final class DriverArrived extends TripPhase {
  const DriverArrived();
}

final class OnTrip extends TripPhase {
  const OnTrip({this.remainingSeconds});

  /// Null when no destination was set: the passenger tells the driver.
  final int? remainingSeconds;
}

final class TripFinished extends TripPhase {
  const TripFinished();
}

final class TripCancelled extends TripPhase {
  const TripCancelled();
}

final class TripFailed extends TripPhase {
  const TripFailed(this.message);
  final String message;
}

/// Where the demo driver starts: about 800 m from the pickup, inside the
/// Zamora test area.
GeoCoordinate demoDriverStart(GeoCoordinate pickup) {
  const offsets = [(0.006, 0.004), (-0.006, -0.004), (0.006, -0.004)];
  for (final (dLat, dLon) in offsets) {
    final candidate = GeoCoordinate(
      pickup.latitude + dLat,
      pickup.longitude + dLon,
    );
    if (isInZamoraPreview(candidate)) return candidate;
  }
  return const GeoCoordinate(-4.0691, -78.9567);
}

/// Below this movement per tick the heading is not recomputed (noise).
const _headingMinMeters = 0.5;

/// Drives the simulated trip with timers so it can be tested with fake time.
class DemoTripController extends ChangeNotifier {
  DemoTripController({
    required this.pickup,
    this.tripRoute,
    required RouteService routes,
    this.searchDuration = const Duration(seconds: 3),
    this.approachDuration = const Duration(seconds: 20),
    this.arrivalPause = const Duration(seconds: 4),
    this.rideDuration = const Duration(seconds: 25),
    this.tick = const Duration(milliseconds: 100),
  }) : _routes = routes;

  final GeoCoordinate pickup;

  /// The ride to the destination; null when the passenger did not set one.
  final TripRoute? tripRoute;
  final RouteService _routes;
  final Duration searchDuration;
  final Duration approachDuration;
  final Duration arrivalPause;
  final Duration rideDuration;
  final Duration tick;

  TripPhase _phase = const SearchingDriver();
  GeoCoordinate? _vehicle;
  List<GeoCoordinate>? _approachPath;
  List<GeoCoordinate>? _remainingRoute;
  double _heading = 0;
  double _progress = 0;
  Timer? _timer;
  bool _started = false;
  bool _stopped = false;

  TripPhase get phase => _phase;

  /// The simulated taxi position, when it is on the map.
  GeoCoordinate? get vehicle => _vehicle;

  /// The street route from the driver to the pickup, while approaching.
  List<GeoCoordinate>? get approachPath => _approachPath;

  /// Compass heading of the taxi, in degrees (0 = north).
  double get heading => _heading;

  /// The street route still ahead of the taxi (shrinks as it moves).
  List<GeoCoordinate>? get remainingRoute => _remainingRoute;

  /// Progress (0..1) of the current leg: approach or ride.
  double get progress => _progress;

  /// Without a destination the passenger ends the ride themselves.
  bool get canFinish => _phase is OnTrip && tripRoute == null;

  bool get canCancel => switch (_phase) {
    SearchingDriver() || DriverApproaching() || DriverArrived() => true,
    OnTrip() || TripFinished() || TripCancelled() || TripFailed() => false,
  };

  void start() {
    if (_started) return;
    _started = true;
    _setPhase(const SearchingDriver());
    _timer = Timer(searchDuration, () => unawaited(_findDriver()));
  }

  void cancel() {
    if (_stopped || !canCancel) return;
    _stop();
    _vehicle = null;
    _approachPath = null;
    _remainingRoute = null;
    _setPhase(const TripCancelled());
  }

  /// Ends a ride that has no destination route.
  void finish() {
    if (_stopped || !canFinish) return;
    _stop();
    _remainingRoute = null;
    _phase = const TripFinished();
    notifyListeners();
  }

  Future<void> _findDriver() async {
    final start = demoDriverStart(pickup);
    try {
      final approach = await _routes.drivingRoute(start, pickup);
      if (_stopped) return;
      _approachPath = approach.path;
      _animate(
        approach.path,
        approachDuration,
        (progress) => DriverApproaching(
          etaSeconds: ((1 - progress) * approach.durationSeconds).round(),
        ),
        _arrive,
      );
    } on RouteUnavailable {
      if (_stopped) return;
      _setPhase(
        const TripFailed(
          'No se pudo simular al conductor. Revisa tu conexión e '
          'inténtalo de nuevo.',
        ),
      );
    }
  }

  void _arrive() {
    _approachPath = null;
    _remainingRoute = null;
    _progress = 1;
    _vehicle = pickup;
    _setPhase(const DriverArrived());
    _timer = Timer(arrivalPause, _ride);
  }

  void _ride() {
    final route = tripRoute;
    if (route == null) {
      _setPhase(const OnTrip());
      return;
    }
    _animate(
      route.path,
      rideDuration,
      (progress) => OnTrip(
        remainingSeconds: ((1 - progress) * route.durationSeconds).round(),
      ),
      () {
        _vehicle = route.path.last;
        _remainingRoute = null;
        _progress = 1;
        _setPhase(const TripFinished());
      },
    );
  }

  void _animate(
    List<GeoCoordinate> path,
    Duration duration,
    TripPhase Function(double progress) phaseFor,
    VoidCallback onDone,
  ) {
    final steps = math.max(1, duration.inMilliseconds ~/ tick.inMilliseconds);
    var step = 0;
    _vehicle = path.first;
    _remainingRoute = path;
    _progress = 0;
    if (path.length > 1) _heading = bearingDegrees(path[0], path[1]);
    _setPhase(phaseFor(0));
    _timer = Timer.periodic(tick, (timer) {
      step++;
      if (step >= steps) {
        timer.cancel();
        onDone();
        return;
      }
      final progress = step / steps;
      final previous = _vehicle;
      final next = pointAlong(path, progress);
      // Keep the last heading while stopped on a vertex.
      if (previous != null &&
          distanceMeters(previous, next) > _headingMinMeters) {
        _heading = bearingDegrees(previous, next);
      }
      _vehicle = next;
      _remainingRoute = remainingPath(path, progress);
      _progress = progress;
      _setPhase(phaseFor(progress));
    });
  }

  void _setPhase(TripPhase value) {
    if (_stopped && value is! TripCancelled) return;
    _phase = value;
    notifyListeners();
  }

  void _stop() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}
