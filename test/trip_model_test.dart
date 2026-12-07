import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/trips/firestore_trips.dart';
import 'package:ztaxi/trips/trip.dart';

void main() {
  test('statuses are stored in Spanish and read back', () {
    for (final status in TripStatus.values) {
      expect(TripStatus.fromWire(status.wire), status);
    }
    expect(TripStatus.searching.wire, 'buscando');
    expect(TripStatus.fromWire('otro'), isNull);
    expect(TripStatus.onBoard.isOpen, isTrue);
    expect(TripStatus.finished.isOpen, isFalse);
    expect(TripStatus.searching.hasDriver, isFalse);
  });

  test('the driver card comes from the approved registration', () {
    final card = TripDriver.fromProfile({
      'name': 'Luis J.',
      'vehicle_make': 'Chevrolet',
      'vehicle_model': 'Aveo',
      'vehicle_number': 'ZAB-1234',
      'vehicle_color': 'Amarillo',
      'unit_number': '12',
      'cooperative': 'Cooperativa Zamora',
    }, phone: '+593990000001');
    expect(card?.vehicle, 'Chevrolet Aveo');
    expect(card?.toMap(), {
      'name': 'Luis J.',
      'plate': 'ZAB-1234',
      'color': 'Amarillo',
      'vehicle': 'Chevrolet Aveo',
      'unit': '12',
      'cooperative': 'Cooperativa Zamora',
      'phone': '+593990000001',
    });
    expect(TripDriver.fromProfile({'name': 'Luis J.'}), isNull);
    expect(TripDriver.fromProfile(null), isNull);
  });

  test('reads a trip document', () {
    final created = DateTime.utc(2026, 12, 5, 14);
    final trip = tripFromFirestore('t1', {
      'passenger_uid': 'p1',
      'passenger_name': 'Ana',
      'passenger_phone': null,
      'pickup': const GeoPoint(-4.0691, -78.9567),
      'destination': null,
      'reference': 'Casa verde',
      'status': 'aceptado',
      'created_at': Timestamp.fromDate(created),
      'driver_uid': 'd1',
      'driver': {
        'name': 'Luis J.',
        'plate': 'ZAB-1234',
        'color': 'Amarillo',
        'vehicle': 'Chevrolet Aveo',
        'unit': '12',
        'cooperative': 'Cooperativa Zamora',
        'phone': null,
      },
      'driver_position': const GeoPoint(-4.07, -78.955),
      'driver_heading': 90,
    });
    expect(trip?.status, TripStatus.accepted);
    expect(trip?.pickup, const GeoCoordinate(-4.0691, -78.9567));
    expect(trip?.destination, isNull);
    expect(trip?.createdAt?.isAtSameMomentAs(created), isTrue);
    expect(trip?.driver?.phone, isNull);
    expect(trip?.driverPosition, const GeoCoordinate(-4.07, -78.955));
    expect(trip?.driverHeading, 90);
  });

  test('dispatch data stays approximate until private details are loaded', () {
    final dispatch = {
      'privacy_version': 1,
      'pickup': const GeoPoint(-4.069, -78.957),
      'status': 'buscando',
    };
    final offered = tripFromFirestore('t2', dispatch)!;
    expect(offered.pickup, const GeoCoordinate(-4.069, -78.957));
    expect(offered.passengerPhone, isNull);
    expect(offered.destination, isNull);
    expect(offered.reference, isNull);

    final assigned =
        tripFromFirestore(
          't2',
          {...dispatch, 'status': 'aceptado'},
          privatePassenger: {
            'passenger_name': 'Persona de prueba',
            'passenger_phone': '+593990000099',
            'pickup': const GeoPoint(-4.0691, -78.9567),
            'destination': const GeoPoint(-4.072, -78.955),
            'reference': 'Entrada de prueba',
          },
        )!;
    expect(assigned.pickup, const GeoCoordinate(-4.0691, -78.9567));
    expect(assigned.destination, const GeoCoordinate(-4.072, -78.955));
    expect(assigned.passengerPhone, '+593990000099');
    expect(assigned.reference, 'Entrada de prueba');
  });

  test('a request the server has not stamped yet has no time', () {
    final trip = tripFromFirestore('t1', {
      'passenger_name': 'Ana',
      'pickup': const GeoPoint(-4.0691, -78.9567),
      'status': 'buscando',
      'created_at': null,
    });
    expect(trip?.createdAt, isNull);
  });

  test('broken documents are ignored', () {
    expect(tripFromFirestore('t1', null), isNull);
    expect(
      tripFromFirestore('t1', {'passenger_name': 'Ana', 'status': 'buscando'}),
      isNull,
    );
    expect(
      tripFromFirestore('t1', {
        'passenger_name': 'Ana',
        'pickup': const GeoPoint(-4.0691, -78.9567),
        'status': 'inventado',
      }),
      isNull,
    );
  });

  test('reads a waiting taxi, skipping ones without server time', () {
    final taxi = availableTaxiFromFirestore('d1', {
      'position': const GeoPoint(-4.069, -78.957),
      'heading': 45,
      'updated_at': Timestamp.fromDate(DateTime.utc(2026, 12, 5)),
    });
    expect(taxi?.heading, 45);
    expect(taxi?.position, const GeoCoordinate(-4.069, -78.957));
    expect(
      availableTaxiFromFirestore('d1', {
        'position': const GeoPoint(-4.069, -78.957),
        'heading': 45,
        'updated_at': null,
      }),
      isNull,
    );
  });
}
