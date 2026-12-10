/// Which implementation backs each layer. The app is built up in stages
/// (docs/08-roadmap.md): in-memory → sqflite → Firebase, sample → live prices.
/// Override per run, e.g.
///   flutter run --dart-define=BACKEND=memory --dart-define=PRICES=sample
/// and move the defaults forward as each stage lands.
enum Backend { memory, sqlite, firebase }

enum PriceMode { sample, live }

class AppConfig {
  /// sqflite by default (stage 4), so the portfolio survives a restart;
  /// `BACKEND=memory` keeps the in-memory sample portfolio for UI work.
  static final backend = Backend.values.byName(
    const String.fromEnvironment('BACKEND', defaultValue: 'sqlite'),
  );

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

  static bool get usesFirebase => backend == Backend.firebase;

  /// Sign-in (S1) only exists once Firebase is in.
  static bool get hasAuth => usesFirebase;
}
