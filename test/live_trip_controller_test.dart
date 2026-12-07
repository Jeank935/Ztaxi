import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/trips/in_memory_trips.dart';
import 'package:ztaxi/trips/live_trip_controller.dart';
import 'package:ztaxi/trips/trip.dart';
import 'package:ztaxi/trips/trip_controller.dart';
import 'package:ztaxi/trips/trip_repository.dart';

import 'support/trip_fakes.dart';

class _Setup {
  _Setup(FakeAsync async) : now = clockOf(async) {
    store = InMemoryTripStore(now: now);
  }

  final DateTime Function() now;
  late final InMemoryTripStore store;
  final routes = FakeRoutes();

  PassengerTrips get passenger =>
      store.passenger('p1', name: 'Ana', phone: '+593991234567');
  DriverTrips get driver => store.driver('d1');

  LiveTripController request({GeoCoordinate? to = destination}) =>
      LiveTripController.request(
        trips: passenger,
        routes: routes,
        request: TripRequest(
          pickup: pickup,
          destination: to,
          reference: 'Casa verde junto a la tienda',
        ),
        now: now,
      )..start();
}

class _WatchingPassengerTrips extends Fake implements PassengerTrips {
  final updates = ControlledTripWatch();

  @override
  Future<String> request(TripRequest request) async => 'watched-trip';

  @override
  Stream<Trip?> watch(String tripId) => updates.watch(tripId);
}

void main() {
  test(
    'replaces a failed passenger subscription even if its stream stays open',
    () {
      fakeAsync((async) {
        final trips = _WatchingPassengerTrips();
        final updates = trips.updates;
        final controller = LiveTripController.request(
          trips: trips,
          routes: FakeRoutes(),
          request: const TripRequest(pickup: pickup),
          now: clockOf(async),
        )..start();
        async.flushMicrotasks();
        expect(updates.events.hasListener, isTrue);
        updates.events.addError(const TripException('No private data offline'));
        async.flushMicrotasks();
        expect(controller.notice, isNotNull);
        expect(updates.events.hasListener, isFalse);

        async.elapse(const Duration(seconds: 5));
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
        expect(controller.phase, isA<DriverApproaching>());
        expect(controller.notice, isNull);
        updates.events.addError(const TripException('Second failure'));
        async.flushMicrotasks();
        controller.dispose();
        async.elapse(const Duration(seconds: 5));
        expect(updates.tripIds, hasLength(2));
        expect(updates.events.hasListener, isFalse);
        unawaited(updates.events.close());
      });
    },
  );

  test('follows a real trip from the request to the end of the ride', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      expect(trip.phase, isA<SearchingDriver>());
      expect(trip.canCancel, isTrue);
      expect(trip.driver, isNull);
      final id = trip.trip?.id ?? fail('no trip');
      expect(setup.store.trip(id)?.reference, 'Casa verde junto a la tienda');

      unawaited(setup.driver.accept(id, driverCard));
      async.flushMicrotasks();
      expect(trip.phase, isA<DriverApproaching>());
      expect(trip.driver?.plate, 'ZAB-1234');
      expect(trip.vehicle, isNull, reason: 'no position shared yet');

      unawaited(setup.driver.sharePosition(id, near, 180));
      async.flushMicrotasks();
      expect(trip.vehicle, near);
      expect(trip.heading, 180);
      expect(trip.remainingRoute, [near, pickup]);
      expect((trip.phase as DriverApproaching).etaSeconds, 180);

      unawaited(setup.driver.advance(id, TripStatus.arrived));
      async.flushMicrotasks();
      expect(trip.phase, isA<DriverArrived>());
      expect(trip.remainingRoute, isNull);

      unawaited(setup.driver.advance(id, TripStatus.onBoard));
      async.flushMicrotasks();
      expect(trip.phase, isA<OnTrip>());
      expect(trip.canCancel, isFalse);
      expect(trip.canFinish, isTrue);

      trip.finish();
      async.flushMicrotasks();
      expect(trip.phase, isA<TripFinished>());
      expect(setup.store.trip(id)?.status, TripStatus.finished);
      trip.dispose();
    });
  });

  test('tells the passenger when the taxi stops sending its position', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      final id = trip.trip?.id ?? '';
      unawaited(setup.driver.accept(id, driverCard));
      unawaited(setup.driver.sharePosition(id, near, 0));
      async.elapse(const Duration(seconds: 60));
      expect(trip.notice, isNull);
      // A stopped taxi still updates its position time.
      unawaited(setup.driver.sharePosition(id, near, 0));
      async.elapse(const Duration(seconds: 60));
      expect(trip.notice, isNull);
      async.elapse(const Duration(seconds: 45));
      expect(trip.notice, contains('No recibimos la ubicación'));
      unawaited(setup.driver.sharePosition(id, pickup, 0));
      async.flushMicrotasks();
      expect(trip.notice, isNull);
      trip.dispose();
    });
  });

  test('gives up after three minutes without a taxi', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      async.elapse(tripSearchTimeout - const Duration(seconds: 1));
      expect(trip.phase, isA<SearchingDriver>());
      async.elapse(const Duration(seconds: 2));
      expect(trip.phase, isA<TripFailed>());
      expect(setup.store.trip(trip.trip?.id ?? '')?.status, TripStatus.noTaxi);
      trip.dispose();
    });
  });

  test('a taxi that accepts in time stops the search timer', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      unawaited(setup.driver.accept(trip.trip?.id ?? '', driverCard));
      async.elapse(tripSearchTimeout * 2);
      expect(trip.phase, isA<DriverApproaching>());
      trip.dispose();
    });
  });

  test('shows why the request could not be sent', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      setup.store.nextFailure = const TripException('Sin conexión.');
      final trip = setup.request();
      async.flushMicrotasks();
      expect(trip.phase, isA<TripFailed>());
      expect((trip.phase as TripFailed).message, 'Sin conexión.');
      trip.dispose();
    });
  });

  test('the passenger cancels while searching and drivers stop seeing it', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      List<Trip>? open;
      final sub = setup.driver.watchOpenRequests().listen((t) => open = t);
      async.flushMicrotasks();
      expect(open, hasLength(1));

      trip.cancel();
      async.flushMicrotasks();
      expect(trip.phase, isA<TripCancelled>());
      expect((trip.phase as TripCancelled).byDriver, isFalse);
      expect(trip.canCancel, isFalse);
      expect(open, isEmpty);
      unawaited(sub.cancel());
      trip.dispose();
    });
  });

  test('tells the passenger when the driver cancels', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      final id = trip.trip?.id ?? '';
      unawaited(setup.driver.accept(id, driverCard));
      unawaited(setup.driver.advance(id, TripStatus.cancelledByDriver));
      async.flushMicrotasks();
      expect(trip.phase, isA<TripCancelled>());
      expect((trip.phase as TripCancelled).byDriver, isTrue);
      trip.dispose();
    });
  });

  test('a failed cancel shows the reason near the button', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      setup.store.nextFailure = const TripException('No se pudo cancelar.');
      trip.cancel();
      async.flushMicrotasks();
      expect(trip.notice, 'No se pudo cancelar.');
      expect(trip.phase, isA<SearchingDriver>());
      expect(trip.canCancel, isTrue);
      trip.dispose();
    });
  });

  test('resumes a trip that was open when the app closed', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final first = setup.request();
      async.flushMicrotasks();
      final id = first.trip?.id ?? '';
      unawaited(setup.driver.accept(id, driverCard));
      async.flushMicrotasks();
      first.dispose();

      Trip? open;
      unawaited(setup.passenger.activeTrip().then((t) => open = t));
      async.flushMicrotasks();
      final resumed = LiveTripController.resume(
        trips: setup.passenger,
        routes: setup.routes,
        trip: open ?? fail('no open trip'),
        now: setup.now,
      )..start();
      async.flushMicrotasks();
      expect(resumed.phase, isA<DriverApproaching>());
      expect(resumed.driver?.name, 'Luis J.');
      resumed.dispose();
    });
  });

  test('a new request shows the open trip the passenger already had', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final first = setup.request();
      async.flushMicrotasks();
      final id = first.trip?.id ?? '';
      unawaited(setup.driver.accept(id, driverCard));
      async.flushMicrotasks();
      // The screen lost track of it, e.g. it was accepted while offline.
      first.dispose();

      final again = setup.request();
      async.flushMicrotasks();
      expect(again.trip?.id, id);
      expect(again.phase, isA<DriverApproaching>());
      again.dispose();
    });
  });

  test('a closed trip keeps being followed in case the server undoes it', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      final id = trip.trip?.id ?? '';
      final open = setup.store.trip(id);
      setup.store.put(open!.copyWith(status: TripStatus.noTaxi));
      async.flushMicrotasks();
      expect(trip.phase, isA<TripFailed>());
      // The server refused the change and the request is back.
      setup.store.put(open);
      unawaited(setup.driver.accept(id, driverCard));
      async.flushMicrotasks();
      expect(trip.phase, isA<DriverApproaching>());
      trip.dispose();
    });
  });

  test('a ride without a destination shows no time left', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request(to: null);
      async.flushMicrotasks();
      final id = trip.trip?.id ?? '';
      unawaited(setup.driver.accept(id, driverCard));
      unawaited(setup.driver.advance(id, TripStatus.arrived));
      unawaited(setup.driver.advance(id, TripStatus.onBoard));
      async.flushMicrotasks();
      final phase = trip.phase as OnTrip;
      expect(phase.hasDestination, isFalse);
      expect(phase.remainingSeconds, isNull);
      trip.dispose();
    });
  });

  test('one open trip per passenger and one taxi per request', () {
    fakeAsync((async) {
      final setup = _Setup(async);
      final trip = setup.request();
      async.flushMicrotasks();
      Object? second;
      unawaited(
        setup.passenger
            .request(const TripRequest(pickup: pickup))
            .then<void>((_) {}, onError: (Object e) => second = e),
      );
      unawaited(setup.driver.accept(trip.trip?.id ?? '', driverCard));
      Object? taken;
      unawaited(
        setup.store
            .driver('d2')
            .accept(trip.trip?.id ?? '', driverCard)
            .then<void>((_) {}, onError: (Object e) => taken = e),
      );
      async.flushMicrotasks();
      expect(second, isA<TripException>());
      expect(taken, isA<TripTaken>());
      trip.dispose();
    });
  });
}
