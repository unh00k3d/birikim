import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_config.dart';
import 'data/local/app_database.dart';
import 'data/repositories/settings_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Stage 5+: Firebase. Earlier stages run without it.
  if (AppConfig.usesFirebase) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      // Keep the user's data on the device: the app opens and saves
      // offline, and queued writes sync once the connection is back.
      FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
    } catch (e) {
      runApp(_SetupErrorApp(e.toString()));
      return;
    }
  }

  // Stage 4+: sqflite (portfolio storage and price cache).
  final needsDb = AppConfig.backend != Backend.memory;
  final db = needsDb ? await AppDatabase.open() : null;

  final settings = await SettingsRepository.create();
  runApp(BirikimApp(settings: settings, db: db));
}

/// Shown when Firebase is not configured yet (docs/09-setup.md).
class _SetupErrorApp extends StatelessWidget {
  const _SetupErrorApp(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Firebase başlatılamadı.\n\n$message', textAlign: TextAlign.center),
        ),
      ),
    ),
  );
}
