import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'maps/address_service.dart';
import 'maps/route_service.dart';
import 'ui/ztaxi_theme.dart';
import 'views/live_entry.dart';

const _host = '10.0.2.2'; // Host loopback as seen by the Android emulator.
const _options = FirebaseOptions(
  apiKey: 'demo-ztaxi-local-api-key',
  appId: '1:1234567890:android:ba5edea0a623d011',
  messagingSenderId: '1234567890',
  projectId: 'demo-ztaxi',
);

Future<void> main() async {
  if (!kDebugMode ||
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.android) {
    throw UnsupportedError(
      'Esta entrada es para el emulador Android en debug.',
    );
  }
  if (osrmBaseUrl.isNotEmpty || nominatimBaseUrl.isNotEmpty) {
    throw StateError(
      'Ejecuta la prueba local con las consultas de mapa desactivadas.',
    );
  }
  WidgetsFlutterBinding.ensureInitialized();
  final app = await Firebase.initializeApp(options: _options);
  if (app.options.projectId != _options.projectId ||
      app.options.appId != _options.appId) {
    throw StateError('La prueba requiere el proyecto local demo-ztaxi.');
  }
  await FirebaseAuth.instance.useAuthEmulator(_host, 9099);
  final firestore = FirebaseFirestore.instance;
  firestore.settings = const Settings(persistenceEnabled: false);
  firestore.useFirestoreEmulator(_host, 8085);
  runApp(
    GetMaterialApp(
      title: 'Ztaxi · prueba local',
      theme: buildZtaxiTheme(),
      home: const LiveEntry(),
    ),
  );
}
