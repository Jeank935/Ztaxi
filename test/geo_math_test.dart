import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/geo_math.dart';

void main() {
  test('distance between two points in Zamora is roughly correct', () {
    // About 0.01 degrees of latitude ≈ 1.11 km.
    final meters = distanceMeters(
      const GeoCoordinate(-4.06, -78.95),
      const GeoCoordinate(-4.07, -78.95),
    );
    expect(meters, closeTo(1112, 5));
  });

  test('distance to the same point is zero', () {
    expect(distanceMeters(zamoraCenter, zamoraCenter), 0);
  });

  test('pointAlong returns the ends and interpolates by length', () {
    const path = [
      GeoCoordinate(-4.06, -78.95),
      GeoCoordinate(-4.07, -78.95),
      GeoCoordinate(-4.07, -78.94),
    ];
    expect(pointAlong(path, 0), path.first);
    expect(pointAlong(path, 1), path.last);
    final middle = pointAlong(path, 0.5);
    // Both legs are about the same length, so half way is the corner.
    expect(middle.latitude, closeTo(-4.07, 0.0002));
    expect(middle.longitude, closeTo(-78.95, 0.0002));
  });

  test('pointAlong clamps fractions and tolerates short paths', () {
    const single = [GeoCoordinate(-4.06, -78.95)];
    expect(pointAlong(single, 0.4), single.first);
    const path = [GeoCoordinate(-4.06, -78.95), GeoCoordinate(-4.07, -78.95)];
    expect(pointAlong(path, -1), path.first);
    expect(pointAlong(path, 2), path.last);
    expect(() => pointAlong(const [], 0.5), throwsArgumentError);
  });

  test('bearing points north, east, south and west', () {
    const origin = GeoCoordinate(-4.07, -78.95);
    expect(
      bearingDegrees(origin, const GeoCoordinate(-4.06, -78.95)),
      closeTo(0, 0.5),
    );
    expect(
      bearingDegrees(origin, const GeoCoordinate(-4.07, -78.94)),
      closeTo(90, 0.5),
    );
    expect(
      bearingDegrees(origin, const GeoCoordinate(-4.08, -78.95)),
      closeTo(180, 0.5),
    );
    expect(
      bearingDegrees(origin, const GeoCoordinate(-4.07, -78.96)),
      closeTo(270, 0.5),
    );
  });

  test('remainingPath starts at the current point and keeps what is ahead', () {
    const path = [
      GeoCoordinate(-4.06, -78.95),
      GeoCoordinate(-4.07, -78.95),
      GeoCoordinate(-4.07, -78.94),
    ];
    expect(remainingPath(path, 0), path);
    expect(remainingPath(path, 1), [path.last]);
    final ahead = remainingPath(path, 0.25);
    expect(ahead, hasLength(3));
    expect(ahead.first.latitude, closeTo(-4.065, 0.0002));
    expect(ahead.sublist(1), path.sublist(1));
    final later = remainingPath(path, 0.75);
    expect(later, hasLength(2));
    expect(later.last, path.last);
  });
}
