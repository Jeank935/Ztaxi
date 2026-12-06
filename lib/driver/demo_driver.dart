import 'dart:async';

import '../maps/geo_coordinate.dart';
import '../maps/position_tracker.dart';
import '../maps/route_service.dart';
import '../trips/demo_trip.dart';
import '../trips/in_memory_trips.dart';
import '../trips/trip.dart';
import '../trips/trip_repository.dart';
import 'driver_shift.dart';

/// Where the demo taxi waits, near Zamora's central park.
const demoDriverPosition = GeoCoordinate(-4.0668, -78.9541);

/// Simulated passengers: pickups within 1 km of [demoDriverPosition].
const _demoPassengers = [
  ('Ana', GeoCoordinate(-4.0691, -78.9567), 'Casa verde junto a la tienda'),
  ('Carlos', GeoCoordinate(-4.0640, -78.9520), 'Frente al colegio'),
  ('María', GeoCoordinate(-4.0702, -78.9530), null),
];

/// A driver shift for the demo: nothing leaves the phone, the taxi stays
/// still and a simulated passenger asks for a taxi a few seconds after
/// going online.
DriverShift demoDriverShift({
  required RouteService routes,
  Duration requestDelay = const Duration(seconds: 5),
}) {
  final store = InMemoryTripStore();
  return DriverShift(
    trips: _DemoDriverTrips(store, requestDelay),
    availability: store.availability('demo-driver'),
    tracker: const _StillTracker(),
    routes: routes,
    card: demoTripDriver,
  );
}

class _StillTracker implements PositionTracker {
  const _StillTracker();

  @override
  Future<void> prepare() async {}

  @override
  Stream<GeoCoordinate> watch() => Stream.value(demoDriverPosition);
}

/// The driver's view of the store, plus a new simulated request each time
/// the driver starts waiting.
class _DemoDriverTrips implements DriverTrips {
  _DemoDriverTrips(this._store, this._delay)
    : _trips = _store.driver('demo-driver');

  final InMemoryTripStore _store;
  final DriverTrips _trips;
  final Duration _delay;
  var _next = 0;

  @override
  Stream<List<Trip>> watchOpenRequests() {
    late final StreamController<List<Trip>> controller;
    StreamSubscription<List<Trip>>? inner;
    Timer? timer;
    controller = StreamController<List<Trip>>(
      onListen: () {
        inner = _trips.watchOpenRequests().listen(
          controller.add,
          onError: controller.addError,
        );
        timer = Timer(_delay, () => unawaited(_sendRequest()));
      },
      onCancel: () {
        timer?.cancel();
        return inner?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> _sendRequest() async {
    final index = _next++;
    final (name, pickup, reference) =
        _demoPassengers[index % _demoPassengers.length];
    await _store
        .passenger('demo-passenger-$index', name: name)
        .request(TripRequest(pickup: pickup, reference: reference));
  }

  @override
  Stream<Trip?> watch(String tripId) => _trips.watch(tripId);

  @override
  Future<Trip?> activeTrip() => _trips.activeTrip();

  @override
  Future<void> accept(String tripId, TripDriver card) =>
      _trips.accept(tripId, card);

  @override
  Future<void> advance(String tripId, TripStatus status) =>
      _trips.advance(tripId, status);

  @override
  Future<void> sharePosition(
    String tripId,
    GeoCoordinate position,
    double heading,
  ) => _trips.sharePosition(tripId, position, heading);
}
