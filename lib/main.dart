import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'data/local/app_database.dart';
import 'data/repositories/settings_repository.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    runApp(_SetupErrorApp(e.toString()));
    return;
  }
  final db = await AppDatabase.open();
  final settings = await SettingsRepository.create();
  runApp(BirikimApp(db: db, settings: settings));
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
