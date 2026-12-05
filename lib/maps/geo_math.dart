import 'dart:math' as math;

import 'geo_coordinate.dart';

const _earthRadiusMeters = 6371000.0;

double _radians(double degrees) => degrees * math.pi / 180;

/// Great-circle distance (haversine). Good enough for city-scale paths.
double distanceMeters(GeoCoordinate a, GeoCoordinate b) {
  final dLat = _radians(b.latitude - a.latitude);
  final dLon = _radians(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_radians(a.latitude)) *
          math.cos(_radians(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadiusMeters * math.asin(math.min(1, math.sqrt(h)));
}

/// Compass bearing from [from] to [to], in degrees (0 = north, 90 = east).
double bearingDegrees(GeoCoordinate from, GeoCoordinate to) {
  final lat1 = _radians(from.latitude);
  final lat2 = _radians(to.latitude);
  final dLon = _radians(to.longitude - from.longitude);
  final y = math.sin(dLon) * math.cos(lat2);
  final x =
      math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  final degrees = math.atan2(y, x) * 180 / math.pi;
  return (degrees + 360) % 360;
}

/// Where [fraction] (0..1) of the path's length falls: the point and the
/// index of the first vertex still ahead of it.
(GeoCoordinate, int) _locate(List<GeoCoordinate> path, double fraction) {
  if (path.isEmpty) throw ArgumentError('A path needs at least one point.');
  if (path.length == 1 || fraction <= 0) return (path.first, 1);
  if (fraction >= 1) return (path.last, path.length);

  final legs = [
    for (var i = 1; i < path.length; i++) distanceMeters(path[i - 1], path[i]),
  ];
  final total = legs.fold<double>(0, (sum, leg) => sum + leg);
  if (total == 0) return (path.first, 1);

  var remaining = total * fraction;
  for (var i = 0; i < legs.length; i++) {
    final leg = legs[i];
    if (remaining <= leg) {
      final t = leg == 0 ? 0.0 : remaining / leg;
      final from = path[i];
      final to = path[i + 1];
      final point = GeoCoordinate(
        from.latitude + (to.latitude - from.latitude) * t,
        from.longitude + (to.longitude - from.longitude) * t,
      );
      return (point, i + 1);
    }
    remaining -= leg;
  }
  return (path.last, path.length);
}

/// The point at [fraction] (0..1) of the path's length.
GeoCoordinate pointAlong(List<GeoCoordinate> path, double fraction) =>
    _locate(path, fraction).$1;

/// The part of [path] still ahead after [fraction] of its length.
List<GeoCoordinate> remainingPath(List<GeoCoordinate> path, double fraction) {
  if (fraction <= 0) return List.unmodifiable(path);
  final (point, next) = _locate(path, fraction);
  final ahead = [point, ...path.skip(next)];
  // Avoid a zero-length first segment when the point is exactly a vertex.
  if (ahead.length > 1 && ahead[0] == ahead[1]) ahead.removeAt(0);
  return List.unmodifiable(ahead);
}
