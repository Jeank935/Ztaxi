import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/trips/trip_format.dart';

void main() {
  test('formats distance in meters or kilometers', () {
    expect(formatDistance(850), '850 m');
    expect(formatDistance(4230), '4.2 km');
  });

  test('formats duration in whole minutes, at least one', () {
    expect(formatDuration(20), '1 min');
    expect(formatDuration(545), '9 min');
  });
}
