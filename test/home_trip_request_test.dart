import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/home.dart';
import 'package:ztaxi/maps/zamora_map.dart';
import 'package:ztaxi/trips/in_memory_trips.dart';

import 'support/trip_fakes.dart';

void main() {
  testWidgets('a marked destination is sent even when routing is disabled', (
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
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(initialPoint: pickup, trips: trips)),
    );
    await tester.pump();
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

    final trip = await trips.activeTrip();
    expect(trip?.pickup, pickup);
    expect(trip?.destination, destination);
    expect(store.writes, ['request']);
    expect(find.text('Buscando un taxi…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
