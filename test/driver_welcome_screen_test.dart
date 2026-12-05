import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/views/driver_welcome_screen.dart';

void main() {
  testWidgets('an approved driver sees the number and can sign out', (
    tester,
  ) async {
    var signedOut = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DriverWelcomeScreen(
          phoneE164: '+593990000001',
          onSignOut: () async => signedOut++,
        ),
      ),
    );

    expect(find.text('Tu cuenta está aprobada.'), findsOneWidget);
    expect(find.text('099 000 0001'), findsOneWidget);

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pump();

    expect(signedOut, 1);
  });
}
