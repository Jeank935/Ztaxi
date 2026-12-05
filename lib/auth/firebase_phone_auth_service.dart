import 'dart:async';
import 'dart:developer';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'phone_auth_service.dart';

/// Acceso con teléfono a través de Firebase Auth (SMS real o números de
/// prueba configurados en la consola).
class FirebasePhoneAuthService implements PhoneAuthService {
  FirebasePhoneAuthService({FirebaseAuth? auth, this.onLateSignIn})
    : _auth = auth ?? FirebaseAuth.instance;

  /// Tiempo que Android espera para leer el SMS por su cuenta.
  static const _autoRetrievalTimeout = Duration(seconds: 60);

  /// Margen para no dejar la pantalla esperando si Firebase no responde.
  static const _responseTimeout = Duration(seconds: 75);

  final FirebaseAuth _auth;

  /// Android puede leer el SMS y abrir la sesión después de mostrar la
  /// pantalla del código. En ese caso no hay nadie esperando la respuesta,
  /// así que se avisa por aquí.
  final Future<void> Function()? onLateSignIn;

  int? _resendToken;

  @override
  Future<SignInStep> requestCode(String phoneE164) {
    final next = Completer<SignInStep>();
    void settle(SignInStep step) {
      if (!next.isCompleted) next.complete(step);
    }

    unawaited(
      _auth
          .verifyPhoneNumber(
            phoneNumber: phoneE164,
            timeout: _autoRetrievalTimeout,
            forceResendingToken: _resendToken,
            verificationCompleted: (credential) async {
              final wasWaiting = next.isCompleted;
              final step = await _signIn(credential);
              settle(step);
              if (wasWaiting && step is SignedIn) await _notifyLateSignIn();
            },
            verificationFailed:
                (error) =>
                    settle(SignInFailed(phoneAuthErrorMessage(error.code))),
            codeSent: (verificationId, resendToken) {
              _resendToken = resendToken;
              settle(AwaitingCode(verificationId));
            },
            codeAutoRetrievalTimeout: (_) {},
          )
          .catchError(
            (Object error) => settle(
              SignInFailed(
                phoneAuthErrorMessage((error as FirebaseAuthException).code),
              ),
            ),
            test: (error) => error is FirebaseAuthException,
          ),
    );

    return next.future.timeout(
      _responseTimeout,
      onTimeout:
          () => const SignInFailed(
            'El servidor no respondió. Revisa tu conexión e inténtalo de nuevo.',
          ),
    );
  }

  @override
  Future<SignInStep> confirmCode({
    required String verificationId,
    required String code,
  }) => _signIn(
    PhoneAuthProvider.credential(verificationId: verificationId, smsCode: code),
  );

  Future<void> _notifyLateSignIn() async {
    try {
      await onLateSignIn?.call();
    } on FirebaseException catch (error) {
      // La sesión ya quedó abierta; al volver a abrir la app entra sola.
      log('No se pudo abrir la cuenta: ${error.code}', name: 'ztaxi.auth');
    }
  }

  Future<SignInStep> _signIn(PhoneAuthCredential credential) async {
    try {
      await _auth.signInWithCredential(credential);
      return const SignedIn();
    } on FirebaseAuthException catch (error) {
      return SignInFailed(phoneAuthErrorMessage(error.code));
    }
  }
}
