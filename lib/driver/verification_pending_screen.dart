import 'dart:async';

import 'package:flutter/material.dart';
import '../ui/ztaxi_theme.dart';

/// Shown after a driver submits the registration, until an administrator
/// approves it.
class VerificationPendingScreen extends StatelessWidget {
  const VerificationPendingScreen({
    super.key,
    this.demoMode = false,
    this.onSignOut,
    this.onTryDriverScreen,
  });

  final bool demoMode;

  /// Demo only: opens the driver's screen with simulated requests.
  final VoidCallback? onTryDriverScreen;

  /// Lets a driver who entered with SMS leave the driver account.
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tu registro')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: ZColors.taxi.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.hourglass_top_rounded,
                    size: 44,
                    color: ZColors.taxi,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Verificación pendiente',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Recibimos tus datos. Los confirmaremos con tu cooperativa; '
                  'mientras tanto todavía no puedes recibir viajes.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  demoMode
                      ? 'Modo demo: el registro se guardó solo en este '
                          'dispositivo mientras la app está abierta. Nadie lo '
                          'revisará.'
                      : 'Cuando te aprobemos, esta pantalla cambiará sola.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: ZColors.muted),
                ),
                if (onTryDriverScreen case final tryIt?) ...[
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: tryIt,
                    child: const Text('Probar la pantalla del taxista'),
                  ),
                ],
                if (onSignOut case final signOut?) ...[
                  const SizedBox(height: 32),
                  OutlinedButton(
                    onPressed: () => unawaited(signOut()),
                    child: const Text('Cerrar sesión'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
