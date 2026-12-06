import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/driver/demo_driver.dart';
import 'package:ztaxi/trips/trip.dart';

import 'support/trip_fakes.dart';

void main() {
  test('the demo sends a nearby request a few seconds after going online', () {
    fakeAsync((async) {
      final shift = demoDriverShift(routes: FakeRoutes());
      unawaited(shift.goOnline());
      async.flushMicrotasks();
      expect(shift.online, isTrue);
      expect(shift.position, demoDriverPosition);
      expect(shift.requests, isEmpty);

      async.elapse(const Duration(seconds: 6));
      expect(shift.requests, hasLength(1));

      unawaited(shift.accept(shift.requests.first.trip.id));
      async.flushMicrotasks();
      expect(shift.trip?.passengerName, 'Ana');
      unawaited(shift.arrived());
      async.flushMicrotasks();
      unawaited(shift.startRide());
      async.flushMicrotasks();
      expect(shift.trip?.status, TripStatus.onBoard);
      unawaited(shift.finishRide());
      async.flushMicrotasks();
      expect(shift.trip, isNull);

      // Waiting again brings the next simulated passenger.
      async.elapse(const Duration(seconds: 6));
      expect(shift.requests.single.trip.passengerName, 'Carlos');
      shift.dispose();
    });
  });
}
