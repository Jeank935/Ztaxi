import 'phone_auth_service.dart';

/// Acceso simulado de la demo: un número y un código fijos, sin servidor ni
/// SMS.
class DemoPhoneAuthService implements PhoneAuthService {
  const DemoPhoneAuthService();

  static const testPhone = '+593990000000';
  static const testCode = '123456';

  @override
  Future<SignInStep> requestCode(String phoneE164) async =>
      phoneE164 == testPhone
          ? const AwaitingCode('demo')
          : const SignInFailed('Usa el teléfono de prueba 0990000000.');

  @override
  Future<SignInStep> confirmCode({
    required String verificationId,
    required String code,
  }) async =>
      code == testCode
          ? const SignedIn()
          : const SignInFailed('Escribe el código de prueba 123456.');
}
