import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/driver/driver_panels.dart';
import 'package:ztaxi/driver/nearby_requests.dart';
import 'package:ztaxi/trips/trip.dart';

import 'support/trip_fakes.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: child,
    ),
  ),
);

Trip _trip(TripStatus status, {String? phone, String? reference}) => Trip(
  id: 't1',
  status: status,
  pickup: pickup,
  destination: destination,
  reference: reference,
  passengerName: 'Ana',
  passengerPhone: phone,
  createdAt: start,
);

void main() {
  testWidgets('offline explains what going online shares', (tester) async {
    var connected = false;
    await tester.pumpWidget(
      _wrap(OfflinePanel(starting: false, onConnect: () => connected = true)),
    );
    expect(find.text('Estás desconectado'), findsOneWidget);
    expect(find.textContaining('lugar aproximado'), findsOneWidget);
    await tester.tap(find.text('Conectarme'));
    expect(connected, isTrue);

    await tester.pumpWidget(
      _wrap(OfflinePanel(starting: true, onConnect: () {})),
    );
    expect(find.text('Revisando tu ubicación…'), findsOneWidget);
  });

  testWidgets('a request shows who, where and how far, and can be taken', (
    tester,
  ) async {
    String? accepted;
    String? dismissed;
    await tester.pumpWidget(
      _wrap(
        WaitingPanel(
          requests: [
            NearbyRequest(
              _trip(TripStatus.searching, reference: 'Casa verde'),
              480,
            ),
            NearbyRequest(_trip(TripStatus.searching), 900),
          ],
          busy: false,
          onAccept: (id) => accepted = id,
          onDismiss: (id) => dismissed = id,
          onDisconnect: () {},
        ),
      ),
    );
    expect(find.text('Nuevo pedido'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Casa verde'), findsOneWidget);
    expect(find.text('A 480 m en línea recta'), findsOneWidget);
    expect(find.text('Hay 1 pedido más cerca.'), findsOneWidget);
    await tester.tap(find.text('Aceptar'));
    await tester.tap(find.text('Ignorar este pedido'));
    expect(accepted, 't1');
    expect(dismissed, 't1');
  });

  testWidgets('without requests the driver waits and can disconnect', (
    tester,
  ) async {
    var disconnected = false;
    await tester.pumpWidget(
      _wrap(
        WaitingPanel(
          requests: const [],
          busy: false,
          onAccept: (_) {},
          onDismiss: (_) {},
          onDisconnect: () => disconnected = true,
        ),
      ),
    );
    expect(find.text('Esperando pedidos'), findsOneWidget);
    await tester.tap(find.text('Desconectarme'));
    expect(disconnected, isTrue);
  });

  testWidgets('the trip panel offers the next step for each status', (
    tester,
  ) async {
    final taps = <String>[];
    Future<void> show(TripStatus status, {String? phone}) => tester.pumpWidget(
      _wrap(
        DriverTripPanel(
          trip: _trip(status, phone: phone),
          etaSeconds: 240,
          busy: false,
          onArrived: () => taps.add('arrived'),
          onStart: () => taps.add('start'),
          onFinish: () => taps.add('finish'),
          onCancel: () => taps.add('cancel'),
        ),
      ),
    );

    await show(TripStatus.accepted, phone: '+593991234567');
    expect(find.text('Ve a recoger a Ana'), findsOneWidget);
    expect(find.text('4 min'), findsOneWidget);
    expect(find.text('Llamar al pasajero'), findsOneWidget);
    await tester.tap(find.text('Llegué'));
    await tester.tap(find.text('Cancelar viaje'));

    await show(TripStatus.arrived);
    expect(find.text('Espera a Ana'), findsOneWidget);
    expect(find.text('Llamar al pasajero'), findsNothing);
    await tester.tap(find.text('Empezar viaje'));

    await show(TripStatus.onBoard);
    expect(find.text('Viaje en curso'), findsOneWidget);
    expect(find.text('Cancelar viaje'), findsNothing);
    expect(find.textContaining('en efectivo'), findsOneWidget);
    await tester.tap(find.text('Terminar viaje'));

    expect(taps, ['arrived', 'cancel', 'start', 'finish']);
  });

  testWidgets('busy buttons do nothing while the server answers', (
    tester,
  ) async {
    var accepted = false;
    await tester.pumpWidget(
      _wrap(
        WaitingPanel(
          requests: [NearbyRequest(_trip(TripStatus.searching), 300)],
          busy: true,
          onAccept: (_) => accepted = true,
          onDismiss: (_) {},
          onDisconnect: () {},
        ),
      ),
    );
    await tester.tap(find.text('Aceptando…'));
    expect(accepted, isFalse);
  });

  testWidgets('the panels fit a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _wrap(
        DriverTripPanel(
          trip: _trip(
            TripStatus.accepted,
            phone: '+593991234567',
            reference: 'Casa verde de dos pisos junto a la tienda del barrio',
          ),
          etaSeconds: 600,
          busy: false,
          onArrived: () {},
          onStart: () {},
          onFinish: () {},
          onCancel: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
