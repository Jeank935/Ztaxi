import '../maps/geo_coordinate.dart';

/// A passenger stops waiting after this long without a taxi, and drivers
/// stop seeing the request.
const tripSearchTimeout = Duration(minutes: 3);

/// Longest reference a passenger can write. `firestore.rules` enforces the
/// same limit.
const tripReferenceMaxLength = 120;

/// `trips/{id}.status`. The stored values are Spanish, like
/// `driver_status`, so administrators can read them in the Firebase console.
enum TripStatus {
  searching('buscando'),
  accepted('aceptado'),
  arrived('llego'),
  onBoard('en_viaje'),
  finished('terminado'),
  cancelled('cancelado'),
  cancelledByDriver('cancelado_taxista'),
  noTaxi('sin_taxi');

  const TripStatus(this.wire);

  final String wire;

  static TripStatus? fromWire(Object? value) {
    for (final status in values) {
      if (status.wire == value) return status;
    }
    return null;
  }

  /// Still waiting for a taxi or under way.
  bool get isOpen => switch (this) {
    searching || accepted || arrived || onBoard => true,
    finished || cancelled || cancelledByDriver || noTaxi => false,
  };

  /// A driver took the trip and has not closed it.
  bool get hasDriver => switch (this) {
    accepted || arrived || onBoard => true,
    searching || finished || cancelled || cancelledByDriver || noTaxi => false,
  };
}

/// What a passenger asks for.
class TripRequest {
  const TripRequest({required this.pickup, this.destination, this.reference});

  final GeoCoordinate pickup;

  /// Optional: the passenger can tell the driver instead.
  final GeoCoordinate? destination;

  /// How to find the passenger ("casa verde junto a la tienda"). Zamora has
  /// almost no house numbers, so this is how people give directions.
  final String? reference;
}

/// The driver as the passenger sees them once the trip is accepted. Copied
/// into the trip because passengers cannot read drivers' profiles;
/// `firestore.rules` checks it against the driver's registration.
class TripDriver {
  const TripDriver({
    required this.name,
    required this.plate,
    required this.color,
    required this.vehicle,
    required this.unit,
    required this.cooperative,
    this.phone,
  });

  final String name;
  final String plate;
  final String color;

  /// Make and model, e.g. "Chevrolet Aveo".
  final String vehicle;
  final String unit;
  final String cooperative;

  /// E.164 number the passenger can call, when the driver has one.
  final String? phone;

  Map<String, Object?> toMap() => {
    'name': name,
    'plate': plate,
    'color': color,
    'vehicle': vehicle,
    'unit': unit,
    'cooperative': cooperative,
    'phone': phone,
  };

  /// Null when [data] is not a complete driver card.
  static TripDriver? fromMap(Object? data) {
    if (data is! Map) return null;
    final name = data['name'];
    final plate = data['plate'];
    final color = data['color'];
    final vehicle = data['vehicle'];
    final unit = data['unit'];
    final cooperative = data['cooperative'];
    final phone = data['phone'];
    if (name is! String ||
        plate is! String ||
        color is! String ||
        vehicle is! String ||
        unit is! String ||
        cooperative is! String) {
      return null;
    }
    return TripDriver(
      name: name,
      plate: plate,
      color: color,
      vehicle: vehicle,
      unit: unit,
      cooperative: cooperative,
      phone: phone is String ? phone : null,
    );
  }

  /// Builds the card from the driver's registration in `users/{uid}`, or
  /// null if the registration is incomplete.
  static TripDriver? fromProfile(
    Map<String, dynamic>? profile, {
    String? phone,
  }) {
    if (profile == null) return null;
    final make = profile['vehicle_make'];
    final model = profile['vehicle_model'];
    if (make is! String || model is! String) return null;
    return fromMap({
      'name': profile['name'],
      'plate': profile['vehicle_number'],
      'color': profile['vehicle_color'],
      'vehicle': '$make $model',
      'unit': profile['unit_number'],
      'cooperative': profile['cooperative'],
      'phone': phone,
    });
  }
}

/// A trip as stored in `trips/{id}`.
class Trip {
  const Trip({
    required this.id,
    required this.status,
    required this.pickup,
    required this.passengerName,
    this.destination,
    this.reference,
    this.passengerPhone,
    this.createdAt,
    this.driverUid,
    this.driver,
    this.driverPosition,
    this.driverHeading = 0,
    this.driverPositionAt,
  });

  final String id;
  final TripStatus status;
  final GeoCoordinate pickup;
  final GeoCoordinate? destination;
  final String? reference;
  final String passengerName;
  final String? passengerPhone;

  /// Server time; null until the server confirms the request.
  final DateTime? createdAt;
  final String? driverUid;
  final TripDriver? driver;

  /// Exact position the driver shares while the trip is under way.
  final GeoCoordinate? driverPosition;
  final double driverHeading;

  /// Server time of the last shared position; it changes with every update
  /// even when the taxi is stopped.
  final DateTime? driverPositionAt;

  Trip copyWith({
    TripStatus? status,
    String? driverUid,
    TripDriver? driver,
    GeoCoordinate? driverPosition,
    double? driverHeading,
    DateTime? driverPositionAt,
  }) => Trip(
    id: id,
    status: status ?? this.status,
    pickup: pickup,
    destination: destination,
    reference: reference,
    passengerName: passengerName,
    passengerPhone: passengerPhone,
    createdAt: createdAt,
    driverUid: driverUid ?? this.driverUid,
    driver: driver ?? this.driver,
    driverPosition: driverPosition ?? this.driverPosition,
    driverHeading: driverHeading ?? this.driverHeading,
    driverPositionAt: driverPositionAt ?? this.driverPositionAt,
  );
}
