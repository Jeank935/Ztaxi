import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/views/passenger_profile_screen.dart';

typedef SavedProfile = ({String name, String? phone});

Future<List<SavedProfile>> pumpProfile(
  WidgetTester tester, {
  Future<void> Function()? onSave,
  VoidCallback? onDriverAccess,
}) async {
  final saved = <SavedProfile>[];
  await tester.pumpWidget(
    MaterialApp(
      home: PassengerProfileScreen(
        onDriverAccess: onDriverAccess,
        onSave: (name, phone) async {
          saved.add((name: name, phone: phone));
          await onSave?.call();
        },
      ),
    ),
  );
  return saved;
}

Future<void> fillAndSubmit(
  WidgetTester tester, {
  String name = '',
  String phone = '',
}) async {
  await tester.enterText(find.byKey(const ValueKey('name-field')), name);
  await tester.enterText(
    find.byKey(const ValueKey('contact-phone-field')),
    phone,
  );
  await tester.tap(find.text('Ir al mapa'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('asks for a name before saving', (tester) async {
    final saved = await pumpProfile(tester);

    await fillAndSubmit(tester, name: '  ');

    expect(find.text('Escribe tu nombre.'), findsOneWidget);
    expect(saved, isEmpty);
  });

  testWidgets('the phone is optional', (tester) async {
    final saved = await pumpProfile(tester);

    await fillAndSubmit(tester, name: '  Ana  ');

    expect(saved, [(name: 'Ana', phone: null)]);
  });

  testWidgets('saves the phone in international format', (tester) async {
    final saved = await pumpProfile(tester);

    await fillAndSubmit(tester, name: 'Ana', phone: '099 123 4567');

    expect(saved, [(name: 'Ana', phone: '+593991234567')]);
  });

  testWidgets('rejects a phone that is not an Ecuadorian mobile', (
    tester,
  ) async {
    final saved = await pumpProfile(tester);

    await fillAndSubmit(tester, name: 'Ana', phone: '12345');

    expect(
      find.text('Escribe un celular de Ecuador, por ejemplo 0991234567.'),
      findsOneWidget,
    );
    expect(saved, isEmpty);
  });

  testWidgets('explains when the profile cannot be saved', (tester) async {
    await pumpProfile(tester, onSave: () async => throw Exception('offline'));

    await fillAndSubmit(tester, name: 'Ana');

    expect(
      find.text('No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('drivers have a way in from the first screen', (tester) async {
    var opened = 0;
    await pumpProfile(tester, onDriverAccess: () => opened++);

    await tester.tap(find.text('¿Eres taxista? Ingresa aquí'));

    expect(opened, 1);
  });

  testWidgets('editing closes the screen only after a successful save', (
    tester,
  ) async {
    var shouldFail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed:
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder:
                            (_) => PassengerProfileScreen(
                              isOnboarding: false,
                              initialName: 'Ana',
                              onSave: (_, _) async {
                                if (shouldFail) throw Exception('offline');
                              },
                            ),
                      ),
                    ),
                child: const Text('Abrir perfil'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir perfil'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Tu perfil'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Tu perfil'), findsNothing);
    expect(find.text('Abrir perfil'), findsOneWidget);
  });
}
