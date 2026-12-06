import 'dart:async';

import '../maps/geo_coordinate.dart';
import 'nearby_taxis.dart';
import 'trip.dart';
import 'trip_repository.dart';

/// Trips kept in memory, with the same rules as `firestore.rules`: one open
/// trip per person, one taxi per request, and only valid status changes.
/// Used by tests and by the demo; nothing leaves the phone.
class InMemoryTripStore {
  InMemoryTripStore({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final _trips = <String, Trip>{};
  final _activeTrip = <String, String>{};
  final _available = <String, AvailableTaxi>{};
  final _changes = StreamController<void>.broadcast(sync: true);
  var _nextId = 0;

  /// When set, the next write fails with it.
  TripException? nextFailure;

  /// Every write that reached the store, newest last.
  final writes = <String>[];

  Trip? trip(String id) => _trips[id];
  Map<String, AvailableTaxi> get available => Map.unmodifiable(_available);

  PassengerTrips passenger(String uid, {required String name, String? phone}) =>
      _PassengerView(this, uid, name, phone);

  DriverTrips driver(String uid) => _DriverView(this, uid);

  TaxiAvailability availability(String uid) => _AvailabilityView(this, uid);

  NearbyTaxisSource get nearbyTaxis => _NearbyView(this);

  /// Writes [trip] as the server would; for tests that need a given state.
  void put(Trip trip) {
    _trips[trip.id] = trip;
    _changed('put ${trip.id}');
  }

  void _write(String what) {
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      throw failure;
    }
    writes.add(what);
  }

  void _changed(String what) => _changes.add(null);

  Stream<T> _watch<T>(T Function() read) {
    late final StreamController<T> controller;
    StreamSubscription<void>? changes;
    controller = StreamController<T>(
      onListen: () {
        controller.add(read());
        changes = _changes.stream.listen((_) => controller.add(read()));
      },
      onCancel: () => changes?.cancel(),
    );
    return controller.stream;
  }

  Trip? _openTripOf(String uid) {
    final id = _activeTrip[uid];
    final trip = id == null ? null : _trips[id];
    return trip != null && trip.status.isOpen ? trip : null;
  }

  void _update(Trip trip, TripStatus status) =>
      _trips[trip.id] = trip.copyWith(status: status);

  void dispose() => unawaited(_changes.close());
}

const _closedMessage = 'Este viaje ya terminó.';

class _PassengerView implements PassengerTrips {
  _PassengerView(this._store, this._uid, this._name, this._phone);

  final InMemoryTripStore _store;
  final String _uid;
  final String _name;
  final String? _phone;

  @override
  Future<String> request(TripRequest request) async {
    if (_store._openTripOf(_uid) != null) throw const TripAlreadyOpen();
    _store._write('request');
    final id = 'trip-${_store._nextId++}';
    _store._trips[id] = Trip(
      id: id,
      status: TripStatus.searching,
      pickup: request.pickup,
      destination: request.destination,
      reference: request.reference,
      passengerName: _name,
      passengerPhone: _phone,
      createdAt: _store._now(),
    );
    _store._activeTrip[_uid] = id;
    _store._changed('request $id');
    return id;
  }

  @override
  Stream<Trip?> watch(String tripId) =>
      _store._watch(() => _store._trips[tripId]);

  @override
  Future<Trip?> activeTrip() async => _store._openTripOf(_uid);

  Future<void> _move(String tripId, Set<TripStatus> from, TripStatus to) async {
    final trip = _store._trips[tripId];
    if (trip == null || _store._activeTrip[_uid] != tripId) {
      throw const TripException('Este viaje no es tuyo.');
    }
    if (!from.contains(trip.status)) throw const TripException(_closedMessage);
    _store._write('${to.wire} $tripId');
    _store._update(trip, to);
    _store._changed('${to.wire} $tripId');
  }

  @override
  Future<void> cancel(String tripId) => _move(tripId, const {
    TripStatus.searching,
    TripStatus.accepted,
    TripStatus.arrived,
  }, TripStatus.cancelled);

  @override
  Future<void> giveUp(String tripId) =>
      _move(tripId, const {TripStatus.searching}, TripStatus.noTaxi);

  @override
  Future<void> finish(String tripId) =>
      _move(tripId, const {TripStatus.onBoard}, TripStatus.finished);
}

class _DriverView implements DriverTrips {
  _DriverView(this._store, this._uid);

  final InMemoryTripStore _store;
  final String _uid;

  static const _transitions = {
    TripStatus.arrived: {TripStatus.accepted},
    TripStatus.onBoard: {TripStatus.arrived},
    TripStatus.finished: {TripStatus.onBoard},
    TripStatus.cancelledByDriver: {TripStatus.accepted, TripStatus.arrived},
  };

  @override
  Stream<List<Trip>> watchOpenRequests() => _store._watch(
    () => [
      for (final trip in _store._trips.values)
        if (trip.status == TripStatus.searching) trip,
    ],
  );

  @override
  Stream<Trip?> watch(String tripId) => _store._watch(() {
    final trip = _store._trips[tripId];
    return trip != null && trip.driverUid == _uid ? trip : null;
  });

  @override
  Future<Trip?> activeTrip() async => _store._openTripOf(_uid);

  @override
  Future<void> accept(String tripId, TripDriver card) async {
    if (_store._openTripOf(_uid) != null) {
      throw const TripException(
        'Termina tu viaje actual antes de aceptar otro.',
      );
    }
    final trip = _store._trips[tripId];
    if (trip == null || trip.status != TripStatus.searching) {
      throw const TripTaken();
    }
    _store._write('accept $tripId');
    _store._trips[tripId] = trip.copyWith(
      status: TripStatus.accepted,
      driverUid: _uid,
      driver: card,
    );
    _store._activeTrip[_uid] = tripId;
    _store._changed('accept $tripId');
  }

  @override
  Future<void> advance(String tripId, TripStatus status) async {
    final trip = _store._trips[tripId];
    if (trip == null || trip.driverUid != _uid) {
      throw const TripException('Este viaje no es tuyo.');
    }
    final allowed = _transitions[status] ?? const <TripStatus>{};
    if (!allowed.contains(trip.status)) {
      throw const TripException(_closedMessage);
    }
    _store._write('${status.wire} $tripId');
    _store._update(trip, status);
    _store._changed('${status.wire} $tripId');
  }

  @override
  Future<void> sharePosition(
    String tripId,
    GeoCoordinate position,
    double heading,
  ) async {
    final trip = _store._trips[tripId];
    if (trip == null || trip.driverUid != _uid || !trip.status.isOpen) return;
    _store.writes.add('position $tripId');
    _store._trips[tripId] = trip.copyWith(
      driverPosition: position,
      driverHeading: heading,
      driverPositionAt: _store._now(),
    );
    _store._changed('position $tripId');
  }
}

class _AvailabilityView implements TaxiAvailability {
  _AvailabilityView(this._store, this._uid);

  final InMemoryTripStore _store;
  final String _uid;

  @override
  Future<void> publish(GeoCoordinate position, int heading) async {
    _store.writes.add('available $_uid');
    _store._available[_uid] = AvailableTaxi(
      id: _uid,
      position: position,
      heading: heading,
      updatedAt: _store._now(),
    );
    _store._changed('available $_uid');
  }

  @override
  Future<void> withdraw() async {
    if (_store._available.remove(_uid) == null) return;
    _store.writes.add('withdraw $_uid');
    _store._changed('withdraw $_uid');
  }
}

class _NearbyView implements NearbyTaxisSource {
  _NearbyView(this._store);

  final InMemoryTripStore _store;

  @override
  Stream<List<AvailableTaxi>> watch() =>
      _store._watch(() => List.unmodifiable(_store._available.values));
}
