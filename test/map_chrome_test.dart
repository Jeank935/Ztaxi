import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/trips/demo_trip.dart';
import 'package:ztaxi/trips/trip_panel.dart';
import 'package:ztaxi/ui/map_chrome.dart';
import 'package:ztaxi/ui/ztaxi_theme.dart';
import 'package:ztaxi/ui/ztaxi_widgets.dart';

void _smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('the map runs just under the sheet corners', (tester) async {
    _smallPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildZtaxiTheme(),
        home: const Scaffold(
          body: MapWithSheet(
            map: ColoredBox(key: ValueKey('map'), color: ZColors.map),
            sheet: SizedBox(key: ValueKey('sheet'), height: 300),
          ),
        ),
      ),
    );
    final map = tester.getRect(find.byKey(const ValueKey('map')));
    final sheet = tester.getRect(find.byKey(const ValueKey('sheet')));
    expect(sheet.bottom, 640);
    expect(sheet.height, 300);
    expect(map.top, 0);
    expect(map.bottom, sheet.top + mapUnderSheet);
  });

  testWidgets('the centre pin says what it marks and hides it while moving', (
    tester,
  ) async {
    Future<void> show({required bool lifted}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CenterPin(label: 'Te recogemos aquí', lifted: lifted),
        ),
      ),
    );
    await show(lifted: false);
    expect(find.text('Te recogemos aquí'), findsOneWidget);
    double opacity() =>
        tester
            .widget<AnimatedOpacity>(
              find.ancestor(
                of: find.text('Te recogemos aquí'),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;
    expect(opacity(), 1);
    await show(lifted: true);
    await tester.pumpAndSettle();
    expect(opacity(), 0);
  });

  testWidgets('a taxi that arrived shows its plate big, on a small phone', (
    tester,
  ) async {
    _smallPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildZtaxiTheme(),
        home: Scaffold(
          body: MapSheet(
            child: ActiveTripPanel(
              phase: const DriverArrived(),
              progress: 0,
              canCancel: true,
              driver: demoTripDriver,
              onCancel: () {},
              onDone: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Busca esta placa'), findsOneWidget);
    expect(find.text(demoTripDriver.plate), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the brand header fits a small phone', (tester) async {
    _smallPhone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildZtaxiTheme(),
        home: const Scaffold(
          body: Padding(padding: EdgeInsets.all(24), child: BrandHeader()),
        ),
      ),
    );
    expect(find.text('Ztaxi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
