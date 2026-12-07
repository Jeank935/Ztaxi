import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'firebase_options.dart';
import 'ui/ztaxi_theme.dart';
import 'views/live_entry.dart';
import 'views/map_demo_login.dart';

// The preview has its own navigation and never creates a Firebase session.
const demoMode = bool.fromEnvironment('ZTAXI_DEMO', defaultValue: true);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Light status bar icons over the dark screens and map.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: ZColors.night,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Elite Taxi · base de Ztaxi',
    ], await rootBundle.loadString('LICENSE'));
  });
  String? configurationError;
  if (!demoMode) {
    try {
      final options = DefaultFirebaseOptions.currentPlatform;
      if (options.apiKey.startsWith('YOUR_')) {
        throw StateError('Configura primero tu proyecto propio de Firebase.');
      }
      await Firebase.initializeApp(options: options);
      // Keep passenger details and exact GPS out of the persistent SDK cache.
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: false,
        sslEnabled: true,
      );
    } catch (_) {
      configurationError =
          'Falta configurar Firebase para usar el acceso real. '
          'La prueba del mapa está disponible con ZTAXI_DEMO=true.';
    }
  }
  runApp(MyApp(configurationError: configurationError));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.configurationError});
  final String? configurationError;

  @override
  Widget build(BuildContext context) => GetMaterialApp(
    title: 'Ztaxi',
    debugShowCheckedModeBanner: false,
    theme: buildZtaxiTheme(),
    home:
        configurationError != null
            ? Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(configurationError!),
                  ),
                ),
              ),
            )
            : demoMode
            ? const MapDemoLogin()
            : const LiveEntry(),
  );
}
