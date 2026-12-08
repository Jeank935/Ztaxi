import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/home.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/location_service.dart';
import 'package:ztaxi/maps/zamora_map.dart';
import 'package:ztaxi/trips/in_memory_trips.dart';

import 'support/trip_fakes.dart';

class _Location implements LocationService {
  GeoCoordinate point = near;
  int readings = 0;

  @override
  Future<GeoCoordinate> currentPosition() async {
    readings++;
    return point;
  }

  @override
  Future<bool> openSettings() async => false;
}

void main() {
  testWidgets('uses GPS only on request and keeps the requested points fixed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // Keep the native map out of this widget test. The callback remains the
    // same one that receives a tap from the map on a real device.
    final messenger = tester.binding.defaultBinaryMessenger;
    const style = 'assets/zamora-night.json';
    rootBundle.evict(style);
    messenger.setMockMessageHandler('flutter/assets', (_) async => null);
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      rootBundle.evict(style);
    });
    final store = InMemoryTripStore();
    addTearDown(store.dispose);
    final trips = store.passenger('fixture-passenger', name: 'Pasajera demo');
    final location = _Location();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          initialPoint: pickup,
          trips: trips,
          locationService: location,
        ),
      ),
    );
    await tester.pump();
    expect(location.readings, 0);
    await tester.tap(find.byTooltip('Usar mi ubicación'));
    await tester.pump();
    expect(location.readings, 1);
    await tester.tap(find.text('Destino (opcional)'));
    await tester.pump();
    tester.widget<ZamoraMap>(find.byType(ZamoraMap)).onSelect(destination);
    await tester.pump();
    await tester.tap(find.text('Ver ruta y pedir'));
    await tester.pump();
    expect(
      find.textContaining('ruta por calles no está disponible'),
      findsOneWidget,
    );
    final request = find.text('Pedir Ztaxi');
    await tester.ensureVisible(request);
    await tester.tap(request);
    await tester.pump();

    location.point = far;
    await tester.pump(const Duration(seconds: 15));
    final trip = await trips.activeTrip();
    expect(location.readings, 1);
    expect(trip?.pickup, near);
    expect(trip?.destination, destination);
    expect(store.writes, ['request']);
    expect(find.text('Buscando un taxi…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
