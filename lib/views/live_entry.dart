import 'dart:async';
import 'dart:developer';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controller/auth_controller.dart';

/// Entrada con servidor real. Abre la sesión de este teléfono (anónima para
/// pasajeros) y deja que [AuthController] lleve a la pantalla que
/// corresponde. Si no hay conexión, lo dice y deja reintentar.
class LiveEntry extends StatefulWidget {
  const LiveEntry({super.key});

  @override
  State<LiveEntry> createState() => _LiveEntryState();
}

class _LiveEntryState extends State<LiveEntry> {
  late final AuthController _auth =
      Get.isRegistered<AuthController>()
          ? Get.find<AuthController>()
          : Get.put(AuthController());
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    if (_failed) setState(() => _failed = false);
    try {
      await _auth.openSession();
    } on FirebaseException catch (error) {
      log('No se pudo abrir la sesión: ${error.code}', name: 'ztaxi.auth');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child:
              _failed
                  ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No pudimos conectar con Ztaxi.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Revisa tu conexión a internet.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => unawaited(_open()),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  )
                  : const CircularProgressIndicator(
                    semanticsLabel: 'Abriendo Ztaxi',
                  ),
        ),
      ),
    ),
  );
}
