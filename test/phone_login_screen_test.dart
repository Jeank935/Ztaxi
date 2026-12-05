import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/auth/phone_auth_service.dart';
import 'package:ztaxi/views/phone_login_screen.dart';

/// Records what the screen asks for and answers with preset steps.
class FakePhoneAuthService implements PhoneAuthService {
  FakePhoneAuthService({
    this.onRequest = const AwaitingCode('verification-1'),
    this.onConfirm = const SignedIn(),
  });

  final SignInStep onRequest;
  final SignInStep onConfirm;
  final requestedPhones = <String>[];
  final confirmedCodes = <String>[];

  @override
  Future<SignInStep> requestCode(String phoneE164) async {
    requestedPhones.add(phoneE164);
    return onRequest;
  }

  @override
  Future<SignInStep> confirmCode({
    required String verificationId,
    required String code,
  }) async {
    confirmedCodes.add('$verificationId:$code');
    return onConfirm;
  }
}

Future<void> pumpLogin(
  WidgetTester tester,
  FakePhoneAuthService service, {
  Future<void> Function()? onSignedIn,
}) => tester.pumpWidget(
  MaterialApp(
    home: PhoneLoginScreen(
      service: service,
      copy: PhoneLoginCopy.driver,
      onSignedIn: onSignedIn ?? () async {},
    ),
  ),
);

Future<void> submitPhone(WidgetTester tester, String phone) async {
  await tester.enterText(find.byKey(const ValueKey('phone-field')), phone);
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
}

Future<void> submitCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const ValueKey('code-field')), code);
  await tester.tap(find.text('Entrar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rejects a number that is not an Ecuadorian mobile', (
    tester,
  ) async {
    final service = FakePhoneAuthService();
    await pumpLogin(tester, service);

    await submitPhone(tester, '072605123');

    expect(
      find.text('Escribe un celular de Ecuador, por ejemplo 0991234567.'),
      findsOneWidget,
    );
    expect(service.requestedPhones, isEmpty);
  });

  testWidgets('sends the normalized number and says where the code went', (
    tester,
  ) async {
    final service = FakePhoneAuthService();
    await pumpLogin(tester, service);

    await submitPhone(tester, '099 123 4567');

    expect(service.requestedPhones, ['+593991234567']);
    expect(find.text('Código de 6 dígitos'), findsOneWidget);
    expect(find.text('Lo enviamos al 099 123 4567.'), findsOneWidget);
  });

  testWidgets('keeps the person on the phone step when sending fails', (
    tester,
  ) async {
    final service = FakePhoneAuthService(
      onRequest: const SignInFailed('Sin conexión.'),
    );
    await pumpLogin(tester, service);

    await submitPhone(tester, '0991234567');

    expect(find.text('Sin conexión.'), findsOneWidget);
    expect(find.byKey(const ValueKey('phone-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('code-field')), findsNothing);
  });

  testWidgets('asks for all six digits before calling the server', (
    tester,
  ) async {
    final service = FakePhoneAuthService();
    await pumpLogin(tester, service);
    await submitPhone(tester, '0991234567');

    await submitCode(tester, '123');

    expect(find.text('Escribe los 6 dígitos del código.'), findsOneWidget);
    expect(service.confirmedCodes, isEmpty);
  });

  testWidgets('shows the reason and does not enter when the code is wrong', (
    tester,
  ) async {
    var entered = false;
    final service = FakePhoneAuthService(
      onConfirm: const SignInFailed('El código no es correcto.'),
    );
    await pumpLogin(tester, service, onSignedIn: () async => entered = true);
    await submitPhone(tester, '0991234567');

    await submitCode(tester, '111111');

    expect(service.confirmedCodes, ['verification-1:111111']);
    expect(find.text('El código no es correcto.'), findsOneWidget);
    expect(entered, isFalse);
  });

  testWidgets('opens the account after a correct code', (tester) async {
    var entered = 0;
    final service = FakePhoneAuthService();
    await pumpLogin(tester, service, onSignedIn: () async => entered++);
    await submitPhone(tester, '0991234567');

    await submitCode(tester, '123456');

    expect(entered, 1);
  });

  testWidgets('explains when the account cannot be opened', (tester) async {
    final service = FakePhoneAuthService();
    await pumpLogin(
      tester,
      service,
      onSignedIn: () async => throw Exception('offline'),
    );
    await submitPhone(tester, '0991234567');

    await submitCode(tester, '123456');

    expect(
      find.text(
        'No pudimos abrir tu cuenta. Revisa tu conexión e inténtalo de nuevo.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('changing the phone goes back to the number step', (
    tester,
  ) async {
    final service = FakePhoneAuthService();
    await pumpLogin(tester, service);
    await submitPhone(tester, '0991234567');

    await tester.tap(find.text('Cambiar teléfono'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('phone-field')), findsOneWidget);
    expect(find.byKey(const ValueKey('code-field')), findsNothing);
  });

  testWidgets('retrying after the account fails to open keeps the code', (
    tester,
  ) async {
    var attempts = 0;
    final service = FakePhoneAuthService();
    await pumpLogin(
      tester,
      service,
      onSignedIn: () async {
        attempts++;
        if (attempts == 1) throw Exception('offline');
      },
    );
    await submitPhone(tester, '0991234567');
    await submitCode(tester, '123456');

    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(service.confirmedCodes, ['verification-1:123456']);
  });

  testWidgets('enters even if the screen closed while the code was checked', (
    tester,
  ) async {
    final confirmation = Completer<SignInStep>();
    var entered = 0;
    final service = _SlowConfirmService(confirmation.future);
    await tester.pumpWidget(
      MaterialApp(
        home: PhoneLoginScreen(
          service: service,
          copy: PhoneLoginCopy.driver,
          onSignedIn: () async => entered++,
        ),
      ),
    );
    await submitPhone(tester, '0991234567');
    await tester.enterText(find.byKey(const ValueKey('code-field')), '123456');
    await tester.tap(find.text('Entrar'));
    await tester.pump();

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    confirmation.complete(const SignedIn());
    await tester.pumpAndSettle();

    expect(entered, 1);
  });
}

/// Sends the code at once but holds the confirmation until the test says so.
class _SlowConfirmService extends FakePhoneAuthService {
  _SlowConfirmService(this._confirmation);

  final Future<SignInStep> _confirmation;

  @override
  Future<SignInStep> confirmCode({
    required String verificationId,
    required String code,
  }) => _confirmation;
}
