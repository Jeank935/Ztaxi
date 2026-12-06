import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/demo_phone_auth_service.dart';
import '../driver/demo_driver.dart';
import '../driver/driver_home_screen.dart';
import '../driver/driver_onboarding_screen.dart';
import '../driver/driver_repository.dart';
import '../driver/verification_pending_screen.dart';
import '../home.dart';
import '../maps/route_service.dart';
import 'phone_login_screen.dart';

/// Vista previa aislada. Nunca abre sesión en Firebase ni envía un SMS.
class MapDemoLogin extends StatelessWidget {
  const MapDemoLogin({super.key});

  @override
  Widget build(BuildContext context) => PhoneLoginScreen(
    service: const DemoPhoneAuthService(),
    copy: PhoneLoginCopy.demo,
    onSignedIn: () async {
      if (!context.mounted) return;
      unawaited(
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder:
                (routeContext) => HomeScreen(
                  demoMode: true,
                  onDriverAccess: () => _openDemoRegistration(routeContext),
                ),
          ),
        ),
      );
    },
  );
}

/// Registro de taxista de la demo: se guarda solo en memoria y nadie lo
/// revisa.
void _openDemoRegistration(BuildContext context) {
  final navigator = Navigator.of(context);
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder:
            (_) => DriverOnboardingScreen(
              repository: InMemoryDriverRepository(),
              demoMode: true,
              onSubmitted: () async {
                unawaited(
                  navigator.pushReplacement(
                    MaterialPageRoute<void>(
                      builder:
                          (pendingContext) => VerificationPendingScreen(
                            demoMode: true,
                            onTryDriverScreen:
                                () => _openDemoDriver(pendingContext),
                          ),
                    ),
                  ),
                );
              },
            ),
      ),
    ),
  );
}

/// Pantalla del taxista de la demo: pedidos simulados, sin servidor.
void _openDemoDriver(BuildContext context) {
  unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => DriverHomeScreen(
              shift: demoDriverShift(routes: OsrmRouteService()),
              demoMode: true,
            ),
      ),
    ),
  );
}
