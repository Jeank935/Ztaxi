import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/ecuador_phone.dart';

/// Pantalla provisional del taxista: confirma que su número quedó
/// verificado. Conectarse y recibir pedidos llega en la etapa 2.
class DriverWelcomeScreen extends StatelessWidget {
  const DriverWelcomeScreen({
    super.key,
    required this.phoneE164,
    required this.onSignOut,
  });

  final String? phoneE164;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Ztaxi',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text('Acceso para taxistas'),
            const SizedBox(height: 48),
            Text(
              'Tu número quedó verificado.',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (phoneE164 case final phone?) ...[
              const SizedBox(height: 8),
              Text(
                formatEcuadorMobile(phone),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Muy pronto podrás conectarte y recibir pedidos desde aquí.',
            ),
            const Spacer(),
            OutlinedButton(
              onPressed: () => unawaited(onSignOut()),
              child: const Text('Cerrar sesión'),
            ),
          ],
        ),
      ),
    ),
  );
}
