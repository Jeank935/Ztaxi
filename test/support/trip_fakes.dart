import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/location_service.dart';
import 'package:ztaxi/maps/position_tracker.dart';
import 'package:ztaxi/maps/route_service.dart';
import 'package:ztaxi/trips/trip.dart';

const pickup = GeoCoordinate(-4.0691, -78.9567);
const destination = GeoCoordinate(-4.0720, -78.9510);

/// About 500 m north of [pickup].
const near = GeoCoordinate(-4.0646, -78.9567);

/// About 2 km north of [pickup].
const far = GeoCoordinate(-4.0511, -78.9567);

const driverCard = TripDriver(
  name: 'Luis J.',
  plate: 'ZAB-1234',
  color: 'Amarillo',
  vehicle: 'Chevrolet Aveo',
  unit: '12',
  cooperative: 'Cooperativa Zamora',
  phone: '+593990000001',
);

final start = DateTime.utc(2026, 12, 5, 14);

/// The fake clock of [async], starting at [start].
DateTime Function() clockOf(FakeAsync async) => () => start.add(async.elapsed);

class FakeRoutes implements RouteService {
  FakeRoutes({this.fail = false});

  bool fail;
  final requests = <(GeoCoordinate, GeoCoordinate)>[];

  @override
  Future<TripRoute> drivingRoute(GeoCoordinate from, GeoCoordinate to) async {
    requests.add((from, to));
    if (fail) throw const RouteUnavailable('offline');
    return TripRoute(
      path: [from, to],
      distanceMeters: 900,
      durationSeconds: 180,
    );
  }
}

/// Unlike a server listener that terminates on failure, this source can keep
/// emitting after an error, as an async map over a snapshot stream can do.
class ControlledTripWatch {
  final events = StreamController<Trip?>.broadcast();
  final tripIds = <String>[];

  Stream<Trip?> watch(String tripId) {
    tripIds.add(tripId);
    return events.stream;
  }
}

class FakeTracker implements PositionTracker {
  FakeTracker({this.blocked});

  LocationUnavailable? blocked;
  var _positions = StreamController<GeoCoordinate>.broadcast(sync: true);

  int preparations = 0;

  /// How many times the GPS was opened.
  int watches = 0;

  bool get listening => _positions.hasListener;

  @override
  Future<void> prepare() async {
    preparations++;
    if (blocked case final error?) throw error;
  }

  @override
  Stream<GeoCoordinate> watch() {
    watches++;
    if (_positions.isClosed) {
      _positions = StreamController<GeoCoordinate>.broadcast(sync: true);
    }
    return _positions.stream;
  }

  void move(GeoCoordinate position) => _positions.add(position);

  void fail() => _positions.addError(const LocationUnavailable('GPS apagado.'));

  Future<void> close() => _positions.close();
}
