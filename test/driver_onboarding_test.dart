import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/driver/driver_application.dart';
import 'package:ztaxi/driver/driver_onboarding_screen.dart';
import 'package:ztaxi/driver/driver_repository.dart';
import 'package:ztaxi/driver/photo_field.dart';
import 'package:ztaxi/driver/verification_pending_screen.dart';

// 1x1 PNG so Image.memory can decode the fake photo.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

Future<DriverPhoto?> _fakePicker(PhotoOrigin origin) async =>
    DriverPhoto(bytes: _png, mimeType: 'image/png');

Future<void> _fill(WidgetTester tester, String label, String value) =>
    tester.enterText(find.widgetWithText(TextFormField, label), value);

Future<void> _tapButton(WidgetTester tester, String label) async {
  final button = find.widgetWithText(FilledButton, label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Keeps the registration in memory but, like the server today, stores no
/// photos.
class _NoPhotosRepository extends InMemoryDriverRepository {
  int submits = 0;

  @override
  bool get acceptsPhotos => false;

  @override
  Future<void> submit(DriverApplication application) {
    submits++;
    return super.submit(application);
  }
}

/// A server that never answers, to observe the sending state.
class _SlowRepository implements DriverRepository {
  int submits = 0;

  @override
  bool get acceptsPhotos => true;

  @override
  Future<void> submit(DriverApplication application) {
    submits++;
    return Completer<void>().future;
  }

  @override
  Future<bool> hasPendingApplication() async => false;
}

Future<void> _pumpOnboarding(
  WidgetTester tester,
  DriverRepository repository, {
  Future<void> Function()? onSubmitted,
  Future<void> Function()? onSignOut,
}) => tester.pumpWidget(
  MaterialApp(
    home: DriverOnboardingScreen(
      repository: repository,
      demoMode: true,
      pickPhoto: _fakePicker,
      onSubmitted: onSubmitted ?? () async {},
      onSignOut: onSignOut,
    ),
  ),
);

Future<void> _completePersonalStep(WidgetTester tester) async {
  await _fill(tester, 'Nombre completo', 'Ana Pérez');
  final pickPhoto = find.text('Elegir foto');
  if (pickPhoto.evaluate().isNotEmpty) {
    await tester.tap(pickPhoto.first);
    await tester.pumpAndSettle();
  }
  await _tapButton(tester, 'Continuar');
}

Future<void> _completeVehicleStep(WidgetTester tester) async {
  await _fill(tester, 'Marca', 'Chevrolet');
  await _fill(tester, 'Modelo', 'Aveo');
  await _fill(tester, 'Año', '2018');
  await _fill(tester, 'Placa', 'ZAB1234');
  await _fill(tester, 'Color', 'Amarillo');
  await _tapButton(tester, 'Continuar');
}

Future<void> _completeCooperativeStep(WidgetTester tester) async {
  await _fill(tester, 'Cooperativa', 'Cooperativa Zamora');
  await _fill(tester, 'Número de unidad', '12');
  await _tapButton(tester, 'Revisar');
}

Future<void> _reachReview(WidgetTester tester) async {
  await _completePersonalStep(tester);
  await _completeVehicleStep(tester);
  await _completeCooperativeStep(tester);
}

void main() {
  testWidgets('a double tap on send submits the registration once', (
    tester,
  ) async {
    final repository = _SlowRepository();
    await _pumpOnboarding(tester, repository);
    await _reachReview(tester);

    final send = find.widgetWithText(FilledButton, 'Enviar registro');
    await tester.tap(send);
    await tester.tap(send);
    await tester.pump();

    expect(repository.submits, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('back returns to the previous step and keeps the data', (
    tester,
  ) async {
    await _pumpOnboarding(tester, InMemoryDriverRepository());
    await _completePersonalStep(tester);
    expect(find.text('Tu vehículo'), findsOneWidget);

    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);

    // System back (Android) also goes one step back instead of leaving.
    await _tapButton(tester, 'Continuar');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Tus datos'), findsOneWidget);
  });

  testWidgets('a driver completes the registration with photos', (
    tester,
  ) async {
    var submitted = 0;
    final repository = InMemoryDriverRepository();
    await _pumpOnboarding(
      tester,
      repository,
      onSubmitted: () async => submitted++,
    );

    // Step 1 requires the profile photo where photos can be stored.
    await _fill(tester, 'Nombre completo', 'Ana Pérez');
    await _tapButton(tester, 'Continuar');
    expect(find.text('Agrega una foto tuya.'), findsOneWidget);
    await tester.tap(find.text('Elegir foto').first);
    await tester.pumpAndSettle();
    await _tapButton(tester, 'Continuar');

    // Step 2 validates the plate.
    await _fill(tester, 'Placa', 'ZA1234');
    await _tapButton(tester, 'Continuar');
    expect(find.textContaining('3 letras'), findsOneWidget);
    await _completeVehicleStep(tester);

    // Step 3 requires the cooperative; document photos are optional.
    expect(find.text('Cooperativa y documentos'), findsOneWidget);
    expect(find.text('Licencia de conducir'), findsOneWidget);
    await _tapButton(tester, 'Revisar');
    expect(find.text('Escribe el nombre de tu cooperativa.'), findsOneWidget);
    expect(find.text('Escribe tu número de unidad.'), findsOneWidget);
    await _completeCooperativeStep(tester);

    expect(find.text('ZAB-1234'), findsOneWidget);
    expect(find.text('Cooperativa Zamora'), findsOneWidget);
    expect(find.text('Documentos'), findsOneWidget);
    await _tapButton(tester, 'Enviar registro');

    expect(await repository.hasPendingApplication(), isTrue);
    expect(submitted, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without photo storage the registration asks for no photos', (
    tester,
  ) async {
    final repository = _NoPhotosRepository();
    await _pumpOnboarding(tester, repository);

    expect(find.text('Foto de perfil'), findsNothing);
    await _completePersonalStep(tester);
    await _completeVehicleStep(tester);
    expect(find.text('Tu cooperativa'), findsOneWidget);
    expect(find.text('Licencia de conducir'), findsNothing);
    await _completeCooperativeStep(tester);

    expect(find.text('Documentos'), findsNothing);
    await _tapButton(tester, 'Enviar registro');
    expect(repository.submits, 1);
  });

  testWidgets('a retry after the next screen fails does not resend', (
    tester,
  ) async {
    var attempts = 0;
    final repository = _NoPhotosRepository();
    await _pumpOnboarding(
      tester,
      repository,
      onSubmitted: () async {
        attempts++;
        if (attempts == 1) throw Exception('offline');
      },
    );
    await _reachReview(tester);

    await _tapButton(tester, 'Enviar registro');
    expect(find.textContaining('Recibimos tu registro'), findsOneWidget);
    await _tapButton(tester, 'Enviar registro');

    expect(repository.submits, 1);
    expect(attempts, 2);
  });

  testWidgets('editing after a failed attempt sends the new data', (
    tester,
  ) async {
    var attempts = 0;
    final repository = _NoPhotosRepository();
    await _pumpOnboarding(
      tester,
      repository,
      onSubmitted: () async {
        attempts++;
        if (attempts == 1) throw Exception('offline');
      },
    );
    await _reachReview(tester);
    await _tapButton(tester, 'Enviar registro');

    await tester.tap(find.text('Atrás'));
    await tester.pumpAndSettle();
    await _fill(tester, 'Número de unidad', '34');
    await _tapButton(tester, 'Revisar');
    expect(find.text('34'), findsOneWidget);
    await _tapButton(tester, 'Enviar registro');

    expect(repository.submits, 2);
    expect(attempts, 2);
  });

  testWidgets('a driver can sign out from the registration', (tester) async {
    var signedOut = 0;
    await _pumpOnboarding(
      tester,
      _NoPhotosRepository(),
      onSignOut: () async => signedOut++,
    );

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pump();

    expect(signedOut, 1);
  });

  testWidgets('the registration fits a small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpOnboarding(
      tester,
      InMemoryDriverRepository(),
      onSignOut: () async {},
    );
    await tester.tap(find.text('Elegir foto').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the pending screen offers sign out only when it can', (
    tester,
  ) async {
    var signedOut = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: VerificationPendingScreen(onSignOut: () async => signedOut++),
      ),
    );
    expect(find.text('Verificación pendiente'), findsOneWidget);
    await tester.tap(find.text('Cerrar sesión'));
    await tester.pump();
    expect(signedOut, 1);

    await tester.pumpWidget(
      const MaterialApp(home: VerificationPendingScreen(demoMode: true)),
    );
    expect(find.text('Cerrar sesión'), findsNothing);
  });
}
