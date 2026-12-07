import 'dart:async';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../maps/geo_coordinate.dart';
import 'nearby_taxis.dart';
import 'trip.dart';
import 'trip_repository.dart';

// Firestore schema (see firestore.rules):
// trips/{id}: approximate pickup, status, timestamps and assignment.
// trips/{id}/private/passenger: contact details and exact coordinates.
// available_taxis/{driverUid}: position (≈110 m), heading, updated_at.
// users/{uid}.active_trip: the person's open trip, one at a time.

const _writeTimeout = Duration(seconds: 15);
const _connectionMessage =
    'No se pudo conectar con Ztaxi. Revisa tu internet e inténtalo de nuevo.';

/// Name and optional contact phone the driver sees on a request.
class PassengerIdentity {
  const PassengerIdentity({required this.name, this.phone});

  final String name;
  final String? phone;
}

GeoCoordinate? _point(Object? value) =>
    value is GeoPoint ? GeoCoordinate(value.latitude, value.longitude) : null;

GeoPoint _geoPoint(GeoCoordinate point) =>
    GeoPoint(point.latitude, point.longitude);

String? _text(Object? value) => value is String ? value : null;

/// Reads `trips/{id}`; null when the document is missing or malformed.
Trip? tripFromFirestore(
  String id,
  Map<String, dynamic>? data, {
  Map<String, dynamic>? privatePassenger,
}) {
  if (data == null) return null;
  final status = TripStatus.fromWire(data['status']);
  final split = data['privacy_version'] == 1;
  final details = split ? privatePassenger : data;
  final pickup = _point(details?['pickup'] ?? data['pickup']);
  final name =
      split && details == null ? 'Pasajero' : details?['passenger_name'];
  if (status == null || pickup == null || name is! String) return null;
  final created = data['created_at'];
  final positionAt = data['driver_position_at'];
  final heading = data['driver_heading'];
  return Trip(
    id: id,
    status: status,
    pickup: pickup,
    destination: _point(details?['destination']),
    reference: _text(details?['reference']),
    passengerName: name,
    passengerPhone: _text(details?['passenger_phone']),
    createdAt: created is Timestamp ? created.toDate() : null,
    driverUid: _text(data['driver_uid']),
    driver: TripDriver.fromMap(data['driver']),
    driverPosition: _point(data['driver_position']),
    driverHeading: heading is num ? heading.toDouble() : 0,
    driverPositionAt: positionAt is Timestamp ? positionAt.toDate() : null,
  );
}

/// Reads `available_taxis/{uid}`; null while the server time is pending or
/// when the document is malformed.
AvailableTaxi? availableTaxiFromFirestore(
  String id,
  Map<String, dynamic> data,
) {
  final position = _point(data['position']);
  final heading = data['heading'];
  final updated = data['updated_at'];
  if (position == null || updated is! Timestamp) return null;
  return AvailableTaxi(
    id: id,
    position: position,
    heading: heading is num ? heading.round() : 0,
    updatedAt: updated.toDate(),
  );
}

class FirestoreTrips implements PassengerTrips, DriverTrips {
  FirestoreTrips({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    PassengerIdentity Function()? passenger,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _passenger = passenger;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final PassengerIdentity Function()? _passenger;

  CollectionReference<Map<String, dynamic>> get _trips =>
      _db.collection('trips');

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  String _uid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const TripException('Tu sesión se cerró. Vuelve a abrir Ztaxi.');
    }
    return uid;
  }

  /// Turns server and network errors into [TripException]s.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on TripException {
      rethrow;
    } on TimeoutException catch (error) {
      log('Trip write timed out: $error', name: 'ztaxi.trips');
      throw const TripException(_connectionMessage);
    } on FirebaseException catch (error) {
      log('Trip write failed: ${error.code}', name: 'ztaxi.trips');
      throw const TripException(_connectionMessage);
    }
  }

  // ---- Passenger ----

  @override
  Future<String> request(TripRequest request) async {
    final uid = _uid();
    final identity = _passenger?.call();
    final name = identity?.name.trim() ?? '';
    if (name.isEmpty) {
      throw const TripException(
        'Escribe tu nombre en tu perfil antes de pedir un taxi.',
      );
    }
    final reference = request.reference?.trim();
    final destination = request.destination;
    final trip = _trips.doc();
    // A transaction, unlike a plain write, fails at once without internet
    // instead of sending the request minutes later.
    await _guard(
      () => _db.runTransaction<void>((transaction) async {
        final user = await transaction.get(_user(uid));
        final previousId = user.data()?['active_trip'];
        DocumentSnapshot<Map<String, dynamic>>? previous;
        if (previousId is String) {
          previous = await transaction.get(_trips.doc(previousId));
        }
        final previousStatus = TripStatus.fromWire(previous?.data()?['status']);
        if (previousStatus != null && previousStatus.hasDriver) {
          throw const TripAlreadyOpen();
        }
        if (previous != null && previousStatus == TripStatus.searching) {
          // A request the app lost track of: close it before the new one.
          transaction.update(previous.reference, {
            'status': TripStatus.noTaxi.wire,
            'status_at': FieldValue.serverTimestamp(),
          });
        }
        transaction.set(trip, {
          'passenger_uid': uid,
          'privacy_version': 1,
          'pickup': _geoPoint(approximatePosition(request.pickup)),
          'status': TripStatus.searching.wire,
          'created_at': FieldValue.serverTimestamp(),
          'status_at': FieldValue.serverTimestamp(),
        });
        transaction.set(trip.collection('private').doc('passenger'), {
          'passenger_name': name,
          'passenger_phone': identity?.phone,
          'pickup': _geoPoint(request.pickup),
          'destination': destination == null ? null : _geoPoint(destination),
          'reference':
              reference == null || reference.isEmpty ? null : reference,
        });
        transaction.set(_user(uid), {
          'active_trip': trip.id,
        }, SetOptions(merge: true));
      }, timeout: _writeTimeout),
    );
    return trip.id;
  }

  @override
  Stream<Trip?> watch(String tripId) {
    // Private fields are immutable. Keep them in memory for this subscription,
    // rather than reading them again on each position update.
    Map<String, dynamic>? details;
    final uid = _uid();
    return _trips
        .doc(tripId)
        .snapshots()
        // A missing offline cache entry says nothing about the server.
        .where((snapshot) => snapshot.exists || !snapshot.metadata.isFromCache)
        .asyncMap((snapshot) async {
          if (_uid() != uid) {
            throw const TripException(
              'La sesión cambió. Vuelve a abrir tu viaje.',
            );
          }
          return _tripForParticipant(
            snapshot,
            loadDetails: () async {
              details ??= await _readPassengerDetails(snapshot.reference);
              return details;
            },
          );
        });
  }

  Future<Map<String, dynamic>?> _readPassengerDetails(
    DocumentReference<Map<String, dynamic>> trip,
  ) async {
    final snapshot = await trip
        .collection('private')
        .doc('passenger')
        .get(const GetOptions(source: Source.server))
        .timeout(_writeTimeout);
    return snapshot.data();
  }

  Future<Trip?> _tripForParticipant(
    DocumentSnapshot<Map<String, dynamic>> snapshot, {
    Future<Map<String, dynamic>?> Function()? loadDetails,
  }) async {
    final data = snapshot.data();
    if (data?['privacy_version'] != 1) {
      return tripFromFirestore(snapshot.id, data);
    }

    final uid = _uid();
    final status = TripStatus.fromWire(data!['status']);
    if (data['passenger_uid'] == uid ||
        (data['driver_uid'] == uid && status?.hasDriver == true)) {
      final details =
          await (loadDetails?.call() ??
              _readPassengerDetails(snapshot.reference));
      if (_uid() != uid || details == null) {
        throw const TripException('No se pudieron cargar los datos del viaje.');
      }
      return tripFromFirestore(snapshot.id, data, privatePassenger: details);
    }
    return tripFromFirestore(snapshot.id, data);
  }

  @override
  Future<Trip?> activeTrip() => _guard(() async {
    final user = await _user(_uid()).get().timeout(_writeTimeout);
    final tripId = user.data()?['active_trip'];
    if (tripId is! String) return null;
    final snapshot = await _trips.doc(tripId).get().timeout(_writeTimeout);
    final trip = await _tripForParticipant(snapshot);
    return trip != null && trip.status.isOpen ? trip : null;
  });

  /// Changes the status. Without internet the change stays queued and the
  /// screen already shows it; the server applies it when the phone is back.
  Future<void> _setStatus(
    String tripId,
    TripStatus status,
    String rejected,
  ) async {
    try {
      await _trips
          .doc(tripId)
          .update({
            'status': status.wire,
            'status_at': FieldValue.serverTimestamp(),
          })
          .timeout(_writeTimeout);
    } on TimeoutException {
      log('Status ${status.wire} queued offline', name: 'ztaxi.trips');
    } on FirebaseException catch (error) {
      log('Status ${status.wire} failed: ${error.code}', name: 'ztaxi.trips');
      throw TripException(
        error.code == 'permission-denied' ? rejected : _connectionMessage,
      );
    }
  }

  @override
  Future<void> cancel(String tripId) => _setStatus(
    tripId,
    TripStatus.cancelled,
    'Este viaje ya no se puede cancelar.',
  );

  @override
  Future<void> giveUp(String tripId) =>
      _setStatus(tripId, TripStatus.noTaxi, 'Un taxi ya aceptó tu viaje.');

  @override
  Future<void> finish(String tripId) =>
      _setStatus(tripId, TripStatus.finished, 'Este viaje ya terminó.');

  // ---- Driver ----

  @override
  Stream<List<Trip>> watchOpenRequests() {
    // Older requests can no longer be taken; leaving them out also leaves out
    // requests a passenger's phone abandoned.
    final since = Timestamp.fromDate(
      DateTime.now().subtract(tripSearchTimeout),
    );
    return _trips
        .where('status', isEqualTo: TripStatus.searching.wire)
        .where('privacy_version', isEqualTo: 1)
        .where('created_at', isGreaterThan: since)
        .snapshots()
        .map(
          (query) => [
            for (final doc in query.docs)
              if (tripFromFirestore(doc.id, doc.data()) case final trip?) trip,
          ],
        );
  }

  @override
  Future<void> accept(String tripId, TripDriver card) async {
    final uid = _uid();
    final trip = _trips.doc(tripId);
    await _guard(() async {
      try {
        await _acceptTransaction(uid, trip, card);
      } on FirebaseException catch (error) {
        if (error.code != 'permission-denied') rethrow;
        throw await _acceptRefused(trip);
      }
    });
  }

  Future<void> _acceptTransaction(
    String uid,
    DocumentReference<Map<String, dynamic>> trip,
    TripDriver card,
  ) {
    final tripId = trip.id;
    return _db.runTransaction<void>((transaction) async {
      final current = await transaction.get(trip);
      if (current.data()?['status'] != TripStatus.searching.wire) {
        throw const TripTaken();
      }
      final me = await transaction.get(_user(uid));
      final previousId = me.data()?['active_trip'];
      if (previousId is String && previousId != tripId) {
        final previous = await transaction.get(_trips.doc(previousId));
        final status = TripStatus.fromWire(previous.data()?['status']);
        if (status != null && status.isOpen) {
          throw const TripException(
            'Termina tu viaje actual antes de aceptar otro.',
          );
        }
      }
      transaction.update(trip, {
        'status': TripStatus.accepted.wire,
        'status_at': FieldValue.serverTimestamp(),
        'driver_uid': uid,
        'driver': card.toMap(),
      });
      transaction.set(_user(uid), {
        'active_trip': tripId,
      }, SetOptions(merge: true));
    }, timeout: _writeTimeout);
  }

  /// Why the server refused an accept. Drivers can no longer read a request
  /// once it is taken or cancelled, so that is the usual answer.
  Future<TripException> _acceptRefused(
    DocumentReference<Map<String, dynamic>> trip,
  ) async {
    try {
      final snapshot = await trip
          .get(const GetOptions(source: Source.server))
          .timeout(_writeTimeout);
      if (snapshot.data()?['status'] == TripStatus.searching.wire) {
        return const TripException(
          'No se pudo aceptar con tus datos de registro. Cierra y vuelve a '
          'abrir Ztaxi; si sigue pasando, avisa al administrador.',
        );
      }
    } on FirebaseException catch (error) {
      log('Refused request unreadable: ${error.code}', name: 'ztaxi.trips');
    } on TimeoutException {
      log('Refused request check timed out', name: 'ztaxi.trips');
    }
    return const TripTaken();
  }

  @override
  Future<void> advance(String tripId, TripStatus status) => _setStatus(
    tripId,
    status,
    'El viaje ya cambió. Revisa su estado en la pantalla.',
  );

  @override
  Future<void> sharePosition(
    String tripId,
    GeoCoordinate position,
    double heading,
  ) async {
    try {
      await _trips
          .doc(tripId)
          .update({
            'driver_position': _geoPoint(position),
            'driver_heading': heading.round() % 360,
            'driver_position_at': FieldValue.serverTimestamp(),
          })
          .timeout(_writeTimeout);
    } on TimeoutException {
      log('Position queued offline', name: 'ztaxi.trips');
    } on FirebaseException catch (error) {
      log('Position not shared: ${error.code}', name: 'ztaxi.trips');
    }
  }
}

/// `available_taxis/{uid}` of the signed-in driver.
class FirestoreTaxiAvailability implements TaxiAvailability {
  FirestoreTaxiAvailability({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  DocumentReference<Map<String, dynamic>>? get _doc {
    final uid = _auth.currentUser?.uid;
    return uid == null ? null : _db.collection('available_taxis').doc(uid);
  }

  @override
  Future<void> publish(GeoCoordinate position, int heading) async {
    try {
      await _doc
          ?.set({
            'position': _geoPoint(position),
            'heading': heading,
            'updated_at': FieldValue.serverTimestamp(),
          })
          .timeout(_writeTimeout);
    } on TimeoutException {
      log('Availability queued offline', name: 'ztaxi.driver');
    } on FirebaseException catch (error) {
      log('Availability not published: ${error.code}', name: 'ztaxi.driver');
    }
  }

  @override
  Future<void> withdraw() async {
    try {
      await _doc?.delete().timeout(_writeTimeout);
    } on TimeoutException {
      log('Withdrawal queued offline', name: 'ztaxi.driver');
    } on FirebaseException catch (error) {
      log('Availability not withdrawn: ${error.code}', name: 'ztaxi.driver');
    }
  }
}

/// Taxis waiting for passengers, for the passenger's map.
class FirestoreNearbyTaxis implements NearbyTaxisSource {
  FirestoreNearbyTaxis({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<List<AvailableTaxi>> watch() => _db
      .collection('available_taxis')
      .snapshots()
      .map(
        (query) => [
          for (final doc in query.docs)
            if (availableTaxiFromFirestore(doc.id, doc.data()) case final taxi?)
              taxi,
        ],
      );
}
