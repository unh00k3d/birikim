import 'package:flutter/foundation.dart';

/// Which implementation backs each layer. The app is built up in stages
/// (docs/08-roadmap.md): in-memory → sqflite → Firebase, sample → live prices.
/// Override per run, e.g.
///   flutter run --dart-define=BACKEND=memory --dart-define=PRICES=sample
/// and move the defaults forward as each stage lands.
enum Backend { memory, sqlite, firebase }

enum PriceMode { sample, live }

class AppConfig {
  /// The version shown in settings; matches `version:` in pubspec.yaml
  /// (checked by test/app_version_test.dart).
  static const version = '1.0.0';

  /// Firebase by default (stage 5) where it is configured, so the
  /// portfolio is kept per account and synced; sqflite elsewhere.
  /// `BACKEND=sqlite` keeps the portfolio on the device only and
  /// `BACKEND=memory` gives the in-memory sample portfolio for UI work.
  static final backend = const bool.hasEnvironment('BACKEND')
      ? Backend.values.byName(const String.fromEnvironment('BACKEND'))
      : defaultBackend(defaultTargetPlatform, web: kIsWeb);

  /// Firebase is only configured for Android (lib/firebase_options.dart);
  /// other platforms fall back to the sqflite backend.
  static Backend defaultBackend(TargetPlatform platform, {bool web = false}) =>
      !web && platform == TargetPlatform.android ? Backend.firebase : Backend.sqlite;

  /// Live prices by default; `PRICES=sample` gives the design's fixed prices
  /// without network access.
  static final prices = PriceMode.values.byName(
    const String.fromEnvironment('PRICES', defaultValue: 'live'),
  );

  /// Start the in-memory backend with the design's sample portfolio, so the
  /// screens can be built against realistic data.
  static const seedSample = bool.fromEnvironment('SEED_SAMPLE', defaultValue: true);

  /// The sqflite backend holds the user's real portfolio, so it starts
  /// empty and only gets the sample (once, into an empty database) when
  /// `SEED_SAMPLE=true` is passed explicitly.
  static const seedSampleIntoSqlite =
      bool.hasEnvironment('SEED_SAMPLE') && bool.fromEnvironment('SEED_SAMPLE');

  /// "Google ile devam et" on S1. Needs the Google provider enabled in the
  /// Firebase console and the build machine's SHA-1 registered
  /// (docs/09-setup.md); `--dart-define=GOOGLE_SIGN_IN=false` hides it.
  static const googleSignIn = bool.fromEnvironment('GOOGLE_SIGN_IN', defaultValue: true);

  static bool get usesFirebase => backend == Backend.firebase;

  /// Sign-in (S1) only exists once Firebase is in.
  static bool get hasAuth => usesFirebase;
}
