import '../maps/geo_coordinate.dart';
import '../maps/geo_math.dart';
import '../trips/trip.dart';

/// A request a driver can take, with the straight-line distance to it.
class NearbyRequest {
  const NearbyRequest(this.trip, this.distanceMeters);

  final Trip trip;
  final double distanceMeters;
}

const _firstRingAge = Duration(seconds: 15);
const _firstRingMeters = 1000.0;
const _secondRingAge = Duration(seconds: 30);
const _secondRingMeters = 3000.0;

/// Like the cooperative's radio: the closest taxis hear a request first,
/// and it reaches farther the longer nobody takes it.
double requestRadiusMeters(Duration age) {
  if (age < _firstRingAge) return _firstRingMeters;
  if (age < _secondRingAge) return _secondRingMeters;
  return double.infinity;
}

/// The requests [driver] should see now, closest first. Each driver's phone
/// does this filtering, so a waiting taxi's position never has to reach the
/// server.
List<NearbyRequest> requestsFor({
  required GeoCoordinate driver,
  required Iterable<Trip> open,
  required DateTime now,
  Set<String> dismissed = const {},
}) {
  final visible = <NearbyRequest>[];
  for (final trip in open) {
    if (trip.status != TripStatus.searching) continue;
    if (dismissed.contains(trip.id)) continue;
    final created = trip.createdAt;
    if (created == null) continue;
    var age = now.difference(created);
    // The phone's clock can be a little ahead of the server's.
    if (age.isNegative) age = Duration.zero;
    if (age > tripSearchTimeout) continue;
    final distance = distanceMeters(driver, trip.pickup);
    if (distance > requestRadiusMeters(age)) continue;
    visible.add(NearbyRequest(trip, distance));
  }
  visible.sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));
  return visible;
}
