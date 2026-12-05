import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/auth/phone_auth_service.dart';

void main() {
  test('a wrong code asks to check it, not to start over', () {
    expect(
      phoneAuthErrorMessage('invalid-verification-code'),
      'El código no es correcto. Revísalo e inténtalo de nuevo.',
    );
  });

  test('an expired code asks for a new one', () {
    expect(
      phoneAuthErrorMessage('session-expired'),
      'El código venció. Toca «Cambiar teléfono» y pide uno nuevo.',
    );
  });

  test('connection and rate limits get their own explanation', () {
    expect(
      phoneAuthErrorMessage('network-request-failed'),
      'Sin conexión. Revisa tu internet e inténtalo de nuevo.',
    );
    expect(
      phoneAuthErrorMessage('too-many-requests'),
      'Demasiados intentos. Espera unos minutos y vuelve a intentarlo.',
    );
  });

  test('server setup problems are not blamed on the person', () {
    for (final code in [
      'operation-not-allowed',
      'app-not-authorized',
      'invalid-app-credential',
      'missing-client-identifier',
    ]) {
      expect(
        phoneAuthErrorMessage(code),
        'El acceso con teléfono no está disponible ahora. Inténtalo más tarde.',
      );
    }
  });

  test('unknown errors fall back to a generic message', () {
    expect(
      phoneAuthErrorMessage('something-new'),
      'No se pudo completar el acceso. Inténtalo de nuevo.',
    );
  });
}
