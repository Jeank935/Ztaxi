import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/route_service.dart';
import 'package:ztaxi/trips/demo_trip.dart';
import 'package:ztaxi/trips/trip_panel.dart';

Widget _wrap(Widget child) =>
    MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

final _route = TripRoute(
  path: const [
    GeoCoordinate(-4.0691, -78.9567),
    GeoCoordinate(-4.072, -78.951),
  ],
  distanceMeters: 4230,
  durationSeconds: 545,
);

void main() {
  testWidgets('review shows addresses and route, no price, and requests', (
    tester,
  ) async {
    var requested = false;
    await tester.pumpWidget(
      _wrap(
        RouteReviewPanel(
          pickupLabel: 'Calle Diego de Vaca',
          destinationLabel: 'Parque Central',
          route: RouteReady(_route),
          onRequest: () => requested = true,
          onEdit: () {},
          onRetry: () {},
        ),
      ),
    );
    expect(find.text('Calle Diego de Vaca'), findsOneWidget);
    expect(find.text('Parque Central'), findsOneWidget);
    expect(find.text('4.2 km'), findsOneWidget);
    expect(find.text('9 min'), findsOneWidget);
    expect(find.text(fareNotice), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    await tester.tap(find.text('Pedir Ztaxi'));
    expect(requested, isTrue);
  });

  testWidgets('review without a route offers a request and a retry', (
    tester,
  ) async {
    var requested = false;
    var retried = false;
    await tester.pumpWidget(
      _wrap(
        RouteReviewPanel(
          pickupLabel: 'A',
          destinationLabel: 'B',
          route: const RouteFailed('No se pudo calcular la ruta.'),
          onRequest: () => requested = true,
          onEdit: () {},
          onRetry: () => retried = true,
        ),
      ),
    );
    expect(find.text(fareNotice), findsOneWidget);
    expect(find.text('por calles'), findsNothing);
    expect(find.text('en auto'), findsNothing);
    await tester.tap(find.text('Pedir Ztaxi'));
    expect(requested, isTrue);
    await tester.tap(find.text('Reintentar'));
    expect(retried, isTrue);
  });

  testWidgets('active trip panel describes each phase', (tester) async {
    Future<void> show(TripPhase phase) => tester.pumpWidget(
      _wrap(
        ActiveTripPanel(
          phase: phase,
          progress: 0.4,
          canCancel: phase is SearchingDriver,
          driver: demoTripDriver,
          onCancel: () {},
          onDone: () {},
        ),
      ),
    );

    await show(const SearchingDriver());
    expect(find.text('Buscando un conductor…'), findsOneWidget);
    expect(find.text('Cancelar viaje'), findsOneWidget);

    await show(const DriverApproaching(etaSeconds: 180));
    expect(find.text('Tu Ztaxi está en camino'), findsOneWidget);
    expect(find.text('3'), findsOneWidget); // ETA badge, minutes.
    expect(find.text('ZTX-001'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.4);

    await show(const DriverArrived());
    expect(find.text('Tu Ztaxi llegó'), findsOneWidget);

    await show(const OnTrip(remainingSeconds: 120));
    expect(find.text('En viaje'), findsOneWidget);

    var finished = false;
    await tester.pumpWidget(
      _wrap(
        ActiveTripPanel(
          phase: const OnTrip(hasDestination: false),
          progress: 0,
          canCancel: false,
          canFinish: true,
          onFinish: () => finished = true,
          onCancel: () {},
          onDone: () {},
        ),
      ),
    );
    expect(find.text('Dile al conductor a dónde vas.'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text('Llegué a mi destino'));
    expect(finished, isTrue);

    await show(const TripFinished());
    expect(find.text('Llegaste a tu destino'), findsOneWidget);
    expect(find.text(fareNotice), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    expect(find.text('Listo'), findsOneWidget);

    await show(const TripFailed('Sin conexión.'));
    expect(find.text('Sin conexión.'), findsOneWidget);
  });
}
