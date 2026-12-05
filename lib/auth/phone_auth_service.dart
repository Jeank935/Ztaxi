/// Paso siguiente del acceso con teléfono. Cada llamada al servicio devuelve
/// el paso al que avanza la persona.
sealed class SignInStep {
  const SignInStep();
}

/// Se envió un código por SMS; falta que la persona lo escriba.
final class AwaitingCode extends SignInStep {
  const AwaitingCode(this.verificationId);
  final String verificationId;
}

/// La sesión quedó abierta (código correcto o verificación automática).
final class SignedIn extends SignInStep {
  const SignedIn();
}

/// No se pudo avanzar. [message] ya está listo para mostrarse.
final class SignInFailed extends SignInStep {
  const SignInFailed(this.message);
  final String message;
}

/// Acceso con número de teléfono. La demo y Firebase cumplen el mismo
/// contrato para que la pantalla de acceso no dependa del servidor.
abstract interface class PhoneAuthService {
  /// Pide el código para [phoneE164], ya validado (p. ej. `+593991234567`).
  Future<SignInStep> requestCode(String phoneE164);

  /// Confirma el [code] recibido para [verificationId].
  Future<SignInStep> confirmCode({
    required String verificationId,
    required String code,
  });
}

/// Traduce los códigos de error de Firebase Auth a mensajes para la persona.
String phoneAuthErrorMessage(String code) => switch (code) {
  'invalid-phone-number' =>
    'Ese número no es válido. Revisa que sea un celular de Ecuador.',
  'invalid-verification-code' =>
    'El código no es correcto. Revísalo e inténtalo de nuevo.',
  'session-expired' || 'code-expired' =>
    'El código venció. Toca «Cambiar teléfono» y pide uno nuevo.',
  'too-many-requests' =>
    'Demasiados intentos. Espera unos minutos y vuelve a intentarlo.',
  'quota-exceeded' => 'No se pudo enviar el SMS ahora. Inténtalo más tarde.',
  'network-request-failed' =>
    'Sin conexión. Revisa tu internet e inténtalo de nuevo.',
  'operation-not-allowed' ||
  'app-not-authorized' ||
  'invalid-app-credential' ||
  'missing-client-identifier' =>
    'El acceso con teléfono no está disponible ahora. Inténtalo más tarde.',
  _ => 'No se pudo completar el acceso. Inténtalo de nuevo.',
};
