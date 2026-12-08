import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/driver/driver_shift.dart';
import 'package:ztaxi/driver/nearby_requests.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/location_service.dart';
import 'package:ztaxi/trips/in_memory_trips.dart';
import 'package:ztaxi/trips/nearby_taxis.dart';
import 'package:ztaxi/trips/trip.dart';
import 'package:ztaxi/trips/trip_repository.dart';

import 'support/trip_fakes.dart';

/// The driver waits at the pickup used by most tests.
const _exact = GeoCoordinate(-4.06912, -78.95678);

class _Setup {
  _Setup(FakeAsync async, {LocationUnavailable? blocked})
    : now = clockOf(async),
      tracker = FakeTracker(blocked: blocked) {
    store = InMemoryTripStore(now: now);
  }

  final DateTime Function() now;
  final FakeTracker tracker;
  late final InMemoryTripStore store;
  final routes = FakeRoutes();

  DriverShift shift({String uid = 'd1', DriverTrips? trips}) => DriverShift(
    trips: trips ?? store.driver(uid),
    availability: store.availability(uid),
    tracker: tracker,
    routes: routes,
    card: driverCard,
    now: now,
  );

  PassengerTrips passenger(String uid) => store.passenger(uid, name: 'Ana');

  String request(FakeAsync async, GeoCoordinate at, {String uid = 'p1'}) {
    String? id;
    unawaited(
      passenger(uid).request(TripRequest(pickup: at)).then((v) => id = v),
    );
    async.flushMicrotasks();
    return id ?? fail('request not sent');
  }

  int writes(String prefix) =>
      store.writes.where((w) => w.startsWith(prefix)).length;
}

DriverShift _online(_Setup setup, FakeAsync async, {DriverTrips? trips}) {
  final shift = setup.shift(trips: trips);
  unawaited(shift.goOnline());
  async.flushMicrotasks();
  setup.tracker.move(_exact);
  async.flushMicrotasks();
  return shift;
}

class _WatchingDriverTrips extends Fake implements DriverTrips {
  _WatchingDriverTrips({this.offer});

  final Trip? offer;
  final updates = ControlledTripWatch();

  @override
  Stream<List<Trip>> watchOpenRequests() =>
      Stream.value([if (offer case final trip?) trip]);

  @override
  Future<void> accept(String tripId, TripDriver card) async {}

  @override
  Stream<Trip?> watch(String tripId) => updates.watch(tripId);

  @override
  Future<void> sharePosition(
    String tripId,
    GeoCoordinate position,
    double heading,
  ) async {}
}

void main() {
  group('requestsFor', () {
    Trip trip(String id, GeoCoordinate at, DateTime? created) => Trip(
      id: id,
      status: TripStatus.searching,
      pickup: at,
      passengerName: 'Ana',
      createdAt: created,
    );

    test('reaches farther the longer nobody takes the request', () {
      final requests = [trip('near', near, start), trip('far', far, start)];
      List<String> visibleAt(Duration age) => [
        for (final r in requestsFor(
          driver: pickup,
          open: requests,
          now: start.add(age),
        ))
          r.trip.id,
      ];
      expect(visibleAt(Duration.zero), ['near']);
      expect(visibleAt(const Duration(seconds: 16)), ['near', 'far']);
      expect(visibleAt(const Duration(minutes: 4)), isEmpty);
    });

    test('skips dismissed, unconfirmed and other drivers\' trips', () {
      final open = [
        trip('dismissed', near, start),
        trip('pending', near, null),
        Trip(
          id: 'taken',
          status: TripStatus.accepted,
          pickup: near,
          passengerName: 'Beto',
          createdAt: start,
        ),
        trip('ok', pickup, start),
      ];
      final visible = requestsFor(
        driver: pickup,
        open: open,
        now: start,
        dismissed: {'dismissed'},
      );
      expect([for (final r in visible) r.trip.id], ['ok']);
      expect(visible.single.distanceMeters, lessThan(1));
    });

    test('a phone clock slightly ahead does not hide new requests', () {
      final visible = requestsFor(
        driver: pickup,
        open: [trip('new', near, start.add(const Duration(seconds: 5)))],
        now: start,
      );
      expect(visible, hasLength(1));
    });
  });

  group('approximate positions', () {
    test('round to about 110 m and 45 degrees', () {
      expect(approximatePosition(_exact), const GeoCoordinate(-4.069, -78.957));
      expect(approximateHeading(22), 0);
      expect(approximateHeading(23), 45);
      expect(approximateHeading(350), 0);
    });

    test('taxis that stopped reporting disappear', () {
      final taxis = [
        AvailableTaxi(id: 'a', position: near, heading: 0, updatedAt: start),
        AvailableTaxi(
          id: 'b',
          position: far,
          heading: 0,
          updatedAt: start.subtract(const Duration(minutes: 6)),
        ),
      ];
      final fresh = freshTaxis(taxis, start);
      expect([for (final t in fresh) t.id], ['a']);
      expect(nearestTaxi(taxis, pickup)?.id, 'a');
    });
  });

  test('online, the map gets only an approximate position', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      expect(shift.online, isTrue);
      final published = setup.store.available['d1'];
      expect(published?.position, const GeoCoordinate(-4.069, -78.957));
      expect(published?.position, isNot(_exact));

      // Small moves inside the same cell are not sent.
      setup.tracker.move(const GeoCoordinate(-4.06915, -78.95671));
      async.elapse(const Duration(seconds: 20));
      expect(setup.writes('available'), 1);

      // A new cell is sent, but at most once a minute.
      setup.tracker.move(near);
      async.flushMicrotasks();
      expect(setup.writes('available'), 1);
      async.elapse(const Duration(seconds: 45));
      expect(setup.writes('available'), 2);
      expect(setup.store.available['d1']?.position, approximatePosition(near));

      // A heartbeat keeps a stopped taxi on the map.
      async.elapse(const Duration(minutes: 2));
      expect(setup.writes('available'), 3);

      unawaited(shift.goOffline());
      async.flushMicrotasks();
      expect(setup.store.available, isEmpty);
      expect(setup.tracker.listening, isFalse);
      shift.dispose();
    });
  });

  test('blocked location keeps the driver offline and offers settings', () {
    fakeAsync((async) {
      final setup = _Setup(
        async,
        blocked: const LocationUnavailable(
          'El permiso de ubicación está bloqueado. Actívalo en Ajustes.',
          canOpenSettings: true,
        ),
      );
      final shift = setup.shift();
      unawaited(shift.goOnline());
      async.flushMicrotasks();
      expect(shift.online, isFalse);
      expect(shift.notice, contains('bloqueado'));
      expect(shift.canOpenSettings, isTrue);
      expect(setup.store.available, isEmpty);
      shift.dispose();
    });
  });

  test('availability publishes only points inside the pilot area', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = setup.shift();
      unawaited(shift.goOnline());
      async.flushMicrotasks();
      // Rounding would put this point just inside the pilot area.
      const outside = GeoCoordinate(-4.1401, -78.95678);
      setup.tracker.move(outside);
      async.elapse(const Duration(minutes: 2));
      expect(shift.position, outside);
      expect(setup.writes('available'), 0);
      setup.tracker.move(_exact);
      expect(setup.writes('available'), 1);
      expect(
        setup.store.available['d1']?.position,
        approximatePosition(_exact),
      );
      shift.dispose();
    });
  });

  test('nearby requests come first; farther ones after a while', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      setup.request(async, near, uid: 'p1');
      setup.request(async, far, uid: 'p2');
      expect(shift.requests, hasLength(1));
      async.elapse(const Duration(seconds: 31));
      expect(shift.requests, hasLength(2));
      expect(shift.requests.first.trip.pickup, near);

      shift.dismiss(shift.requests.first.trip.id);
      expect(shift.requests.single.trip.pickup, far);
      shift.dispose();
    });
  });

  test('a whole trip: accept, arrive, ride and finish', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);

      unawaited(shift.accept(id));
      async.flushMicrotasks();
      expect(shift.trip?.status, TripStatus.accepted);
      expect(shift.requests, isEmpty);
      expect(
        setup.store.available,
        isEmpty,
        reason: 'busy taxis leave the map',
      );
      // The passenger sees the exact position, not the approximate one.
      expect(setup.store.trip(id)?.driverPosition, _exact);
      expect(setup.store.trip(id)?.driver?.plate, 'ZAB-1234');
      expect(shift.route, [_exact, near]);
      expect(shift.etaSeconds, 180);

      final shared = setup.writes('position');
      expect(shared, 1);

      unawaited(shift.arrived());
      async.flushMicrotasks();
      expect(shift.trip?.status, TripStatus.arrived);
      unawaited(shift.startRide());
      async.flushMicrotasks();
      expect(shift.trip?.status, TripStatus.onBoard);
      expect(setup.writes('position'), shared);
      unawaited(shift.finishRide());
      async.flushMicrotasks();
      expect(shift.trip, isNull);
      expect(shift.notice, contains('Viaje terminado'));
      expect(shift.online, isTrue);
      expect(setup.store.available, isNotEmpty, reason: 'back on the map');
      shift.dispose();
    });
  });

  test('shares exact movement after 30 seconds and 150 metres', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();

      // 149 m from the last shared fix.
      const below = GeoCoordinate(-4.06778, -78.95678);
      // 151 m from that fix, but only about 2 m from the preceding fix.
      const above = GeoCoordinate(-4.06776, -78.95678);
      async.elapse(const Duration(seconds: 29));
      setup.tracker.move(above);
      expect(shift.position, above);
      expect(setup.writes('position'), 1);
      setup.tracker.move(below);
      async.elapse(const Duration(seconds: 1));
      expect(setup.writes('position'), 1);
      setup.tracker.move(above);
      expect(setup.store.trip(id)?.driverPosition, above);
      expect(setup.writes('position'), 2);

      // Movement is now measured from the updated position.
      async.elapse(const Duration(seconds: 30));
      setup.tracker.move(above);
      expect(setup.writes('position'), 2);
      shift.dispose();
    });
  });

  test('refreshes a stationary taxi at 60 seconds in every phase', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 59));
      expect(setup.writes('position'), 1);
      async.elapse(const Duration(seconds: 1));
      expect(setup.writes('position'), 2);

      unawaited(shift.arrived());
      async.flushMicrotasks();
      unawaited(shift.startRide());
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 59));
      expect(setup.writes('position'), 2);
      async.elapse(const Duration(seconds: 1));
      expect(setup.writes('position'), 3);
      expect(setup.store.trip(id)?.driverPosition, _exact);
      shift.dispose();
    });
  });

  test('a GPS error or invalid fix stops sharing until a valid fix', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      setup.tracker.fail();
      async.elapse(const Duration(seconds: 60));
      expect(setup.writes('position'), 1);
      expect(shift.position, _exact);

      setup.tracker.move(const GeoCoordinate(double.nan, 0));
      expect(setup.writes('position'), 1);
      expect(shift.position, _exact);
      const outside = GeoCoordinate(-4.2, -78.95678);
      setup.tracker.move(outside);
      expect(setup.writes('position'), 1);
      expect(shift.position, outside);
      setup.tracker.move(near);
      expect(setup.writes('position'), 2);
      expect(setup.store.trip(id)?.driverPosition, near);
      expect(shift.notice, isNull);
      shift.dispose();
    });
  });

  test('a closed GPS stream waits for the service and a fresh fix', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      setup.tracker.blocked = const LocationUnavailable.serviceOff();
      unawaited(setup.tracker.close());
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 10));
      expect(setup.tracker.preparations, 2);
      expect(shift.notice, contains('Activa la ubicación'));
      setup.tracker.blocked = null;
      async.elapse(const Duration(seconds: 9));
      expect(setup.tracker.watches, 1);
      async.elapse(const Duration(seconds: 41));
      expect(setup.tracker.preparations, 3);
      expect(setup.tracker.watches, 2);
      expect(setup.writes('position'), 1);
      setup.tracker.move(near);
      expect(setup.writes('position'), 2);
      unawaited(setup.tracker.close());
      async.flushMicrotasks();
      shift.dispose();
      async.elapse(const Duration(seconds: 10));
      expect(setup.tracker.watches, 2);
    });
  });

  test('the GPS retry stops if location permission is denied', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      setup.tracker.blocked = const LocationUnavailable('Permiso denegado.');
      unawaited(setup.tracker.close());
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 1));
      expect(setup.tracker.preparations, 2);
      expect(setup.tracker.watches, 1);
      expect(shift.notice, 'Permiso denegado.');
      shift.dispose();
    });
  });

  test('a request another taxi took shows why and disappears', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(setup.store.driver('d2').accept(id, driverCard));
      // This phone has not heard about it yet.
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      expect(shift.trip, isNull);
      expect(shift.notice, const TripTaken().message);
      expect(shift.requests, isEmpty);
      shift.dispose();
    });
  });

  test('the passenger cancels: the driver is told and waits again', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      unawaited(setup.passenger('p1').cancel(id));
      async.flushMicrotasks();
      expect(shift.trip, isNull);
      expect(shift.notice, 'El pasajero canceló el viaje.');
      expect(shift.online, isTrue);
      shift.dispose();
    });
  });

  test('cannot go offline during a trip; can cancel before pickup', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      unawaited(shift.goOffline());
      async.flushMicrotasks();
      expect(shift.online, isTrue);

      unawaited(shift.cancelTrip());
      async.flushMicrotasks();
      expect(setup.store.trip(id)?.status, TripStatus.cancelledByDriver);
      expect(shift.trip, isNull);
      shift.dispose();
    });
  });

  test('cannot disconnect while an accept waits for the server', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      expect(shift.busy, isTrue);
      unawaited(shift.goOffline());
      async.flushMicrotasks();
      expect(shift.trip?.id, id);
      expect(shift.online, isTrue);
      expect(setup.tracker.listening, isTrue, reason: 'still sharing position');
      shift.dispose();
    });
  });

  test('a request snapshot arriving after the accept is ignored', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(shift.accept(id));
      async.flushMicrotasks();
      final trip = setup.store.trip(id);
      // An old cached copy of the request, still searching.
      setup.store.put(trip!.copyWith(status: TripStatus.searching));
      async.flushMicrotasks();
      expect(shift.trip?.status, TripStatus.accepted);
      shift.dispose();
    });
  });

  test(
    'retries the same driver trip without a first snapshot or cached offer',
    () {
      fakeAsync((async) {
        final trips = _WatchingDriverTrips();
        final updates = trips.updates;
        final shift = _online(_Setup(async), async, trips: trips);
        unawaited(shift.accept('watched-trip'));
        async.flushMicrotasks();
        expect(shift.trip, isNull);
        expect(updates.events.hasListener, isTrue);
        updates.events.addError(const TripException('No private data offline'));
        async.flushMicrotasks();
        expect(shift.notice, isNotNull);
        expect(updates.events.hasListener, isFalse);

        async.elapse(const Duration(seconds: 10));
        expect(updates.tripIds, ['watched-trip', 'watched-trip']);
        updates.events.add(
          const Trip(
            id: 'watched-trip',
            status: TripStatus.accepted,
            pickup: pickup,
            passengerName: 'Ana de prueba',
          ),
        );
        async.flushMicrotasks();
        expect(shift.trip?.id, 'watched-trip');
        expect(shift.notice, isNull);
        updates.events.addError(const TripException('Second failure'));
        async.flushMicrotasks();
        shift.dispose();
        async.elapse(const Duration(seconds: 10));
        expect(updates.tripIds, hasLength(2));
        expect(updates.events.hasListener, isFalse);
        unawaited(updates.events.close());
      });
    },
  );

  test(
    'a GPS fix after accepting waits for the private pickup before routing',
    () {
      fakeAsync((async) {
        final setup = _Setup(async);
        final offer = Trip(
          id: 'watched-trip',
          status: TripStatus.searching,
          pickup: approximatePosition(pickup),
          passengerName: '',
          createdAt: start,
        );
        final trips = _WatchingDriverTrips(offer: offer);
        final shift = _online(setup, async, trips: trips);
        expect(shift.requests.single.trip.pickup, offer.pickup);
        expect(offer.pickup, isNot(pickup));
        unawaited(shift.accept(offer.id));
        async.flushMicrotasks();
        expect(shift.trip?.status, TripStatus.accepted);

        setup.tracker.move(near);
        async.flushMicrotasks();
        expect(setup.routes.requests, isEmpty);
        expect(shift.route, isNull);

        trips.updates.events.add(
          const Trip(
            id: 'watched-trip',
            status: TripStatus.accepted,
            pickup: pickup,
            passengerName: 'Ana de prueba',
          ),
        );
        async.flushMicrotasks();
        expect(setup.routes.requests, [(near, pickup)]);
        expect(shift.route, [near, pickup]);
        shift.dispose();
        unawaited(trips.updates.events.close());
      });
    },
  );

  test('connecting twice at once follows the GPS once', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final shift = setup.shift();
      unawaited(shift.resume());
      unawaited(shift.goOnline());
      unawaited(shift.goOnline());
      async.flushMicrotasks();
      expect(setup.tracker.watches, 1);
      unawaited(shift.goOffline());
      async.flushMicrotasks();
      expect(setup.tracker.listening, isFalse);
      shift.dispose();
    });
  });

  test('picks up the open trip after the app restarts', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final first = _online(setup, async);
      final id = setup.request(async, near);
      unawaited(first.accept(id));
      async.flushMicrotasks();
      first.dispose();
      async.elapse(const Duration(seconds: 40));

      final again = setup.shift();
      unawaited(again.resume());
      async.flushMicrotasks();
      expect(again.trip?.id, id);
      expect(setup.writes('position'), 1);
      setup.tracker.move(_exact);
      expect(setup.writes('position'), 1);
      async.elapse(const Duration(seconds: 20));
      expect(setup.writes('position'), 2);
      async.flushMicrotasks();
      unawaited(again.arrived());
      async.flushMicrotasks();
      expect(setup.store.trip(id)?.status, TripStatus.arrived);
      again.dispose();
    });
  });
}
