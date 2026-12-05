import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/demo_phone_auth_service.dart';
import '../home.dart';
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
            builder: (_) => const HomeScreen(demoMode: true),
          ),
        ),
      );
    },
  );
}
