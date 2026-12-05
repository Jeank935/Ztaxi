import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/ecuador_phone.dart';
import '../auth/phone_auth_service.dart';

/// Textos que cambian entre la demo y el acceso de taxistas.
class PhoneLoginCopy {
  const PhoneLoginCopy({
    required this.phoneTitle,
    required this.phoneLabel,
    required this.phoneHelper,
    required this.codeLabel,
    required this.confirmLabel,
    this.codeHelper,
    this.footer,
    this.initialPhone = '',
  });

  final String phoneTitle;
  final String phoneLabel;
  final String phoneHelper;
  final String codeLabel;
  final String confirmLabel;

  /// Si es `null`, se indica a qué número se envió el código.
  final String? codeHelper;
  final String? footer;
  final String initialPhone;

  static const demo = PhoneLoginCopy(
    phoneTitle: 'Tu viaje empieza aquí.',
    phoneLabel: 'Teléfono de prueba',
    phoneHelper: 'Usa 0990000000. No necesitas tu número real.',
    codeLabel: 'Código de prueba',
    codeHelper: 'Código demo: 123456. No se envía un SMS.',
    confirmLabel: 'Entrar al mapa',
    footer:
        'Acceso simulado para probar el mapa.\n'
        'Sin cuenta, viajes ni cobros reales.',
    initialPhone: '0990000000',
  );

  static const driver = PhoneLoginCopy(
    phoneTitle: 'Acceso para taxistas',
    phoneLabel: 'Tu celular',
    phoneHelper: 'Te enviaremos un código por SMS para verificarlo.',
    codeLabel: 'Código de 6 dígitos',
    confirmLabel: 'Entrar',
  );
}

/// Acceso con celular en dos pasos: número y código de 6 dígitos.
class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({
    super.key,
    required this.service,
    required this.copy,
    required this.onSignedIn,
  });

  final PhoneAuthService service;
  final PhoneLoginCopy copy;

  /// Se llama cuando la sesión queda abierta. Si lanza una excepción, la
  /// pantalla lo explica y deja reintentar.
  final Future<void> Function() onSignedIn;

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  static const _codeLength = 6;
  static final _codePattern = RegExp(r'^\d{6}$');
  static const _openFailed =
      'No pudimos abrir tu cuenta. Revisa tu conexión e inténtalo de nuevo.';

  late final _phone = TextEditingController(text: widget.copy.initialPhone);
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  String? _phoneE164;
  String? _verificationId;
  String? _error;
  bool _busy = false;

  /// El código ya se aceptó; si falló abrir la cuenta, reintentar no vuelve
  /// a enviar el código (ya está usado).
  bool _signedIn = false;

  bool get _awaitingCode => _verificationId != null;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_busy) return;
    if (!_signedIn && !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final step = _signedIn ? const SignedIn() : await _nextStep();
    if (step is SignedIn) {
      // La sesión ya está abierta en el servidor: hay que entrar aunque la
      // persona haya cerrado esta pantalla mientras esperaba.
      _signedIn = true;
      return _enter();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (step case AwaitingCode(:final verificationId)) {
        _verificationId = verificationId;
      }
      if (step case SignInFailed(:final message)) _error = message;
    });
  }

  Future<SignInStep> _nextStep() {
    final verificationId = _verificationId;
    if (verificationId != null) {
      return widget.service.confirmCode(
        verificationId: verificationId,
        code: _code.text.trim(),
      );
    }
    final phone = toEcuadorMobileE164(_phone.text);
    _phoneE164 = phone;
    if (phone == null) {
      return Future.value(const SignInFailed(invalidEcuadorMobileMessage));
    }
    return widget.service.requestCode(phone);
  }

  Future<void> _enter() async {
    try {
      await widget.onSignedIn();
    } on Exception {
      if (mounted) setState(() => _error = _openFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changePhone() => setState(() {
    _verificationId = null;
    _signedIn = false;
    _error = null;
    _code.clear();
  });

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final copy = widget.copy;
    return Scaffold(
      appBar: Navigator.canPop(context) ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Ztaxi',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('Muévete por Zamora.'),
                    const SizedBox(height: 48),
                    Text(
                      _awaitingCode ? 'Un paso más y listo.' : copy.phoneTitle,
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 24),
                    if (_awaitingCode) _codeField(copy) else _phoneField(copy),
                    if (_error case final error?) ...[
                      const SizedBox(height: 8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : () => unawaited(_continue()),
                      child:
                          _busy
                              ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: 'Cargando',
                                ),
                              )
                              : Text(
                                _awaitingCode ? copy.confirmLabel : 'Continuar',
                              ),
                    ),
                    if (_awaitingCode)
                      TextButton(
                        onPressed: _busy ? null : _changePhone,
                        child: const Text('Cambiar teléfono'),
                      ),
                    if (copy.footer case final footer?) ...[
                      const SizedBox(height: 24),
                      Text(
                        footer,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xff52615a)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _phoneField(PhoneLoginCopy copy) => TextFormField(
    key: const ValueKey('phone-field'),
    controller: _phone,
    keyboardType: TextInputType.phone,
    autofillHints: const [AutofillHints.telephoneNumber],
    decoration: InputDecoration(
      labelText: copy.phoneLabel,
      helperText: copy.phoneHelper,
    ),
    validator:
        (value) =>
            toEcuadorMobileE164(value ?? '') == null
                ? invalidEcuadorMobileMessage
                : null,
    onChanged: _clearError,
    onFieldSubmitted: (_) => unawaited(_continue()),
  );

  Widget _codeField(PhoneLoginCopy copy) => TextFormField(
    key: const ValueKey('code-field'),
    controller: _code,
    keyboardType: TextInputType.number,
    maxLength: _codeLength,
    autofocus: true,
    autofillHints: const [AutofillHints.oneTimeCode],
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
      labelText: copy.codeLabel,
      helperText:
          copy.codeHelper ??
          'Lo enviamos al ${formatEcuadorMobile(_phoneE164 ?? '')}.',
    ),
    validator:
        (value) =>
            _codePattern.hasMatch(value?.trim() ?? '')
                ? null
                : 'Escribe los 6 dígitos del código.',
    onChanged: _clearError,
    onFieldSubmitted: (_) => unawaited(_continue()),
  );
}
