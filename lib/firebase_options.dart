// PLACEHOLDER — overwritten by `flutterfire configure` (docs/09-setup.md).
// Until then the app starts on a "Firebase is not configured" screen.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static const bool isConfigured = false;

  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Firebase is not configured. Run `flutterfire configure` (see docs/09-setup.md).',
      );
}
