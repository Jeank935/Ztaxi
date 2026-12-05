import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/ecuador_phone.dart';

/// Lo que el pasajero comparte: su nombre y, si quiere, un celular de
/// contacto (sin verificar). No hay contraseña ni SMS: la cuenta anónima de
/// Firebase identifica a este teléfono.
class PassengerProfileScreen extends StatefulWidget {
  const PassengerProfileScreen({
    super.key,
    required this.onSave,
    this.initialName = '',
    this.initialPhone,
    this.onDriverAccess,
    this.isOnboarding = true,
  });

  /// Recibe el nombre sin espacios sobrantes y el celular en formato E.164
  /// (`null` si no lo dio). Si lanza una excepción, la pantalla lo explica.
  final Future<void> Function(String name, String? phoneE164) onSave;
  final String initialName;

  /// Celular guardado antes, en formato E.164.
  final String? initialPhone;
  final VoidCallback? onDriverAccess;
  final bool isOnboarding;

  @override
  State<PassengerProfileScreen> createState() => _PassengerProfileScreenState();
}

class _PassengerProfileScreenState extends State<PassengerProfileScreen> {
  static const maxNameLength = 40;
  static const _saveFailed =
      'No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.';

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(
    text: switch (widget.initialPhone) {
      final phone? => formatEcuadorMobile(phone),
      null => '',
    },
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final phone = _phone.text.trim();
    try {
      await widget.onSave(
        _name.text.trim(),
        phone.isEmpty ? null : toEcuadorMobileE164(phone),
      );
      if (!widget.isOnboarding && mounted) Navigator.of(context).pop();
    } on Exception {
      if (mounted) setState(() => _error = _saveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Escribe tu nombre.';
    if (name.length > maxNameLength) {
      return 'Usa como máximo $maxNameLength letras.';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final phone = value?.trim() ?? '';
    if (phone.isEmpty) return null;
    return toEcuadorMobileE164(phone) == null
        ? invalidEcuadorMobileMessage
        : null;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Volver atrás mientras se guarda dejaría el guardado sin pantalla.
    canPop: !_saving,
    child: _content(context),
  );

  Widget _content(BuildContext context) => Scaffold(
    appBar: widget.isOnboarding ? null : AppBar(title: const Text('Tu perfil')),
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
                  if (widget.isOnboarding) ...[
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
                      '¿Cómo te llamas?',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'El taxista verá tu nombre para saber a quién recoge.',
                    ),
                    const SizedBox(height: 24),
                  ],
                  TextFormField(
                    key: const ValueKey('name-field'),
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    autofillHints: const [AutofillHints.givenName],
                    decoration: const InputDecoration(labelText: 'Tu nombre'),
                    validator: _validateName,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const ValueKey('contact-phone-field'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: const InputDecoration(
                      labelText: 'Tu celular (opcional)',
                      helperText:
                          'Para que el taxista pueda llamarte si hace falta.',
                    ),
                    validator: _validatePhone,
                    onFieldSubmitted: (_) => unawaited(_save()),
                  ),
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
                    onPressed: _saving ? null : () => unawaited(_save()),
                    child:
                        _saving
                            ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Guardando',
                              ),
                            )
                            : Text(
                              widget.isOnboarding ? 'Ir al mapa' : 'Guardar',
                            ),
                  ),
                  if (widget.onDriverAccess case final openDriverAccess?) ...[
                    const SizedBox(height: 32),
                    TextButton(
                      onPressed: _saving ? null : openDriverAccess,
                      child: const Text('¿Eres taxista? Ingresa aquí'),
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
