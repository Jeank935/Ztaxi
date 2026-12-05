import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/auth/entry_route.dart';

void main() {
  test('a new passenger is asked for a name first', () {
    expect(
      entryRouteFor(isAnonymous: true, profile: null),
      EntryRoute.passengerOnboarding,
    );
  });

  test('a blank saved name still counts as missing', () {
    expect(
      entryRouteFor(isAnonymous: true, profile: {'name': '   '}),
      EntryRoute.passengerOnboarding,
    );
  });

  test('a passenger with a name goes straight to the map', () {
    expect(
      entryRouteFor(isAnonymous: true, profile: {'name': 'Ana'}),
      EntryRoute.passengerHome,
    );
  });

  test('a verified phone account is always a driver', () {
    expect(
      entryRouteFor(isAnonymous: false, profile: null),
      EntryRoute.driverHome,
    );
    expect(
      entryRouteFor(isAnonymous: false, profile: {'name': 'Luis'}),
      EntryRoute.driverHome,
    );
  });
}
