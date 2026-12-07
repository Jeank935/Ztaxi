import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/geo_math.dart';
import 'package:ztaxi/maps/route_service.dart';
import 'package:ztaxi/trips/demo_trip.dart';

const _pickup = GeoCoordinate(-4.0691, -78.9567);
const _destination = GeoCoordinate(-4.0720, -78.9510);

class _FakeRoutes implements RouteService {
  _FakeRoutes({this.fail = false});
  final bool fail;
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

DemoTripController _controller(RouteService routes) => DemoTripController(
  pickup: _pickup,
  tripRoute: TripRoute(
    path: const [_pickup, _destination],
    distanceMeters: 1200,
    durationSeconds: 300,
  ),
  routes: routes,
  searchDuration: const Duration(seconds: 2),
  approachDuration: const Duration(seconds: 4),
  arrivalPause: const Duration(seconds: 2),
  rideDuration: const Duration(seconds: 4),
  tick: const Duration(seconds: 1),
);

void main() {
  test('the driver starts inside the Zamora test area near the pickup', () {
    final start = demoDriverStart(_pickup);
    expect(isInZamoraPreview(start), isTrue);
    expect(start, isNot(_pickup));
    // Near the north-east corner the driver comes from the other side.
    final corner = demoDriverStart(const GeoCoordinate(-4.001, -78.881));
    expect(isInZamoraPreview(corner), isTrue);
  });

  test('without a destination the passenger ends the ride', () {
    fakeAsync((async) {
      final trip = DemoTripController(
        pickup: _pickup,
        routes: _FakeRoutes(),
        searchDuration: const Duration(seconds: 2),
        approachDuration: const Duration(seconds: 4),
        arrivalPause: const Duration(seconds: 2),
        tick: const Duration(seconds: 1),
      );
      trip.start();
      expect(trip.canFinish, isFalse);
      trip.finish();
      expect(trip.phase, isA<SearchingDriver>());
      async.elapse(const Duration(seconds: 9));
      expect(trip.phase, isA<OnTrip>());
      expect((trip.phase as OnTrip).remainingSeconds, isNull);
      expect(trip.vehicle, _pickup);
      expect(trip.canCancel, isFalse);
      expect(trip.canFinish, isTrue);
      async.elapse(const Duration(minutes: 5));
      expect(trip.phase, isA<OnTrip>());
      trip.finish();
      expect(trip.phase, isA<TripFinished>());
      expect(trip.canFinish, isFalse);
      trip.dispose();
    });
  });

  test('goes through search, approach, arrival, ride and finish', () {
    fakeAsync((async) {
      final routes = _FakeRoutes();
      final trip = _controller(routes);
      final phases = <Type>[];
      trip.addListener(() {
        final type = trip.phase.runtimeType;
        if (phases.isEmpty || phases.last != type) phases.add(type);
      });

      trip.start();
      expect(trip.phase, isA<SearchingDriver>());
      expect(trip.vehicle, isNull);

      async.elapse(const Duration(seconds: 2));
      expect(trip.phase, isA<DriverApproaching>());
      expect(routes.requests.single.$2, _pickup);
      expect(trip.vehicle, isNotNull);
      expect((trip.phase as DriverApproaching).etaSeconds, 180);
      expect(trip.remainingRoute, isNotNull);
      expect(trip.remainingRoute!.last, _pickup);
      final before = trip.remainingRoute!;
      async.elapse(const Duration(seconds: 1));
      expect(trip.progress, greaterThan(0));
      expect(
        distanceMeters(trip.remainingRoute!.first, _pickup),
        lessThan(distanceMeters(before.first, _pickup)),
      );
      // The demo driver starts north-east of the pickup, so it heads south-west.
      expect(trip.heading, inInclusiveRange(180, 270));

      async.elapse(const Duration(seconds: 3));
      expect(trip.phase, isA<DriverArrived>());
      expect(trip.vehicle, _pickup);

      async.elapse(const Duration(seconds: 2));
      expect(trip.phase, isA<OnTrip>());
      expect(trip.canCancel, isFalse);

      async.elapse(const Duration(seconds: 4));
      expect(trip.phase, isA<TripFinished>());
      expect(trip.remainingRoute, isNull);
      expect(trip.progress, 1);
      expect(trip.vehicle, _destination);

      expect(phases, [
        SearchingDriver,
        DriverApproaching,
        DriverArrived,
        OnTrip,
        TripFinished,
      ]);
      trip.dispose();
    });
  });

  test('cancelling before pickup stops the simulation', () {
    fakeAsync((async) {
      final trip = _controller(_FakeRoutes());
      trip.start();
      async.elapse(const Duration(seconds: 3));
      expect(trip.canCancel, isTrue);
      trip.cancel();
      expect(trip.phase, isA<TripCancelled>());
      expect(trip.vehicle, isNull);
      async.elapse(const Duration(seconds: 30));
      expect(trip.phase, isA<TripCancelled>());
      trip.dispose();
    });
  });

  test('a trip with a marked destination works without street routes', () {
    fakeAsync((async) {
      final trip = DemoTripController(
        pickup: _pickup,
        hasDestination: true,
        routes: _FakeRoutes(fail: true),
        searchDuration: const Duration(seconds: 2),
        approachDuration: const Duration(seconds: 4),
        arrivalPause: const Duration(seconds: 2),
      );
      trip.start();
      async.elapse(const Duration(seconds: 3));
      expect(trip.phase, isA<DriverApproaching>());
      expect((trip.phase as DriverApproaching).etaSeconds, isNull);
      expect(trip.remainingRoute, isNull);
      async.elapse(const Duration(seconds: 3));
      expect(trip.phase, isA<DriverArrived>());
      expect(trip.vehicle, _pickup);
      async.elapse(const Duration(seconds: 2));
      expect(trip.phase, isA<OnTrip>());
      expect((trip.phase as OnTrip).hasDestination, isTrue);
      expect((trip.phase as OnTrip).remainingSeconds, isNull);
      expect(trip.canFinish, isTrue);
      trip.finish();
      expect(trip.phase, isA<TripFinished>());
      trip.dispose();
    });
  });

  test('disposing mid-trip cancels pending timers', () {
    fakeAsync((async) {
      final trip = _controller(_FakeRoutes());
      trip.start();
      async.elapse(const Duration(seconds: 3));
      trip.dispose();
      async.elapse(const Duration(seconds: 30));
      expect(async.pendingTimers, isEmpty);
    });
  });
}
