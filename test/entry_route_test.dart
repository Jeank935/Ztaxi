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

  test('a driver without a registration is asked to register', () {
    expect(
      entryRouteFor(isAnonymous: false, profile: null),
      EntryRoute.driverRegistration,
    );
    expect(
      entryRouteFor(isAnonymous: false, profile: {'name': 'Luis'}),
      EntryRoute.driverRegistration,
    );
  });

  test('a registered driver waits until an administrator approves', () {
    expect(
      entryRouteFor(
        isAnonymous: false,
        profile: {'name': 'Luis', 'driver_status': 'pendiente'},
      ),
      EntryRoute.driverPending,
    );
  });

  test('an approved driver reaches the driver screen', () {
    expect(
      entryRouteFor(
        isAnonymous: false,
        profile: {'name': 'Luis', 'driver_status': 'aprobado'},
      ),
      EntryRoute.driverHome,
    );
  });

  test('an unknown status is treated as not registered', () {
    expect(
      entryRouteFor(isAnonymous: false, profile: {'driver_status': 'otro'}),
      EntryRoute.driverRegistration,
    );
  });

  test('a passenger account never becomes a driver by its profile', () {
    expect(
      entryRouteFor(
        isAnonymous: true,
        profile: {'name': 'Ana', 'driver_status': 'aprobado'},
      ),
      EntryRoute.passengerHome,
    );
  });
}
