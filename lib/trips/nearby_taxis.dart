import 'dart:async';

import '../maps/geo_coordinate.dart';
import '../maps/geo_math.dart';

/// A taxi waiting for passengers, as passengers see it: an approximate
/// position, without the driver's name or plate.
class AvailableTaxi {
  const AvailableTaxi({
    required this.id,
    required this.position,
    required this.heading,
    required this.updatedAt,
  });

  final String id;
  final GeoCoordinate position;

  /// Compass heading rounded to 45°.
  final int heading;
  final DateTime updatedAt;
}

/// A taxi that has not updated its position in this long is hidden: it lost
/// signal, or the phone or the app closed. Waiting taxis update at least
/// every 2 minutes.
const availableTaxiMaxAge = Duration(minutes: 5);

/// Rounds to three decimals (about 110 m in Zamora). The driver's phone does
/// this before uploading, so the exact position of a waiting taxi never
/// leaves the phone.
GeoCoordinate approximatePosition(GeoCoordinate exact) => GeoCoordinate(
  (exact.latitude * 1000).round() / 1000,
  (exact.longitude * 1000).round() / 1000,
);

/// Compass heading rounded to the nearest 45°, in 0..315.
int approximateHeading(double heading) => ((heading / 45).round() * 45) % 360;

/// Taxis updated within [availableTaxiMaxAge] of [now].
List<AvailableTaxi> freshTaxis(Iterable<AvailableTaxi> taxis, DateTime now) => [
  for (final taxi in taxis)
    if (now.difference(taxi.updatedAt) <= availableTaxiMaxAge) taxi,
];

/// The taxi closest to [point] in a straight line, or null if there is none.
AvailableTaxi? nearestTaxi(Iterable<AvailableTaxi> taxis, GeoCoordinate point) {
  AvailableTaxi? nearest;
  var best = double.infinity;
  for (final taxi in taxis) {
    final distance = distanceMeters(taxi.position, point);
    if (distance < best) {
      best = distance;
      nearest = taxi;
    }
  }
  return nearest;
}

abstract interface class NearbyTaxisSource {
  /// Every taxi currently marked as available, fresh or not.
  Stream<List<AvailableTaxi>> watch();
}

/// The demo's taxis: a few fixed points around the centre of Zamora that
/// stay fresh while the map is open.
class DemoNearbyTaxis implements NearbyTaxisSource {
  const DemoNearbyTaxis({this.refresh = const Duration(seconds: 30)});

  final Duration refresh;

  static const _spots = [
    (-4.0668, -78.9541, 90),
    (-4.0712, -78.9592, 0),
    (-4.0650, -78.9583, 225),
    (-4.0735, -78.9530, 315),
  ];

  @override
  Stream<List<AvailableTaxi>> watch() {
    late final StreamController<List<AvailableTaxi>> controller;
    Timer? timer;
    void emit() => controller.add([
      for (final (index, (lat, lon, heading)) in _spots.indexed)
        AvailableTaxi(
          id: 'demo-$index',
          position: GeoCoordinate(lat, lon),
          heading: heading,
          updatedAt: DateTime.now(),
        ),
    ]);
    controller = StreamController<List<AvailableTaxi>>(
      onListen: () {
        emit();
        timer = Timer.periodic(refresh, (_) => emit());
      },
      onCancel: () => timer?.cancel(),
    );
    return controller.stream;
  }
}
