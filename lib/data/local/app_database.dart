import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local sqflite database (`birikim.db`): the portfolio (holdings and
/// transactions, used by `SqlitePortfolioRepository`), last known prices
/// (offline use) and daily price history (charts). Schema:
/// docs/06-data-model.md.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  /// v1: price tables. v2: holdings and transactions.
  static const version = 2;

  /// Opens (creating or migrating) the database at [path], by default
  /// `birikim.db` in the app's database folder. Tests pass an ffi [factory].
  static Future<AppDatabase> open({String? path, DatabaseFactory? factory}) async {
    final f = factory ?? databaseFactory;
    final db = await f.openDatabase(
      path ?? p.join(await f.getDatabasesPath(), 'birikim.db'),
      options: OpenDatabaseOptions(
        version: version,
        // sqflite leaves foreign keys off; ON DELETE CASCADE needs them.
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await _createPriceTables(db);
          await _createPortfolioTables(db);
        },
        onUpgrade: (db, oldVersion, _) async {
          // Adds tables only, so the cached prices are kept.
          if (oldVersion < 2) await _createPortfolioTables(db);
        },
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _createPriceTables(DatabaseExecutor db) async {
    await db.execute('''
    CREATE TABLE price_latest (
      instrument_id TEXT PRIMARY KEY,
      price_try     REAL NOT NULL,
      fetched_at    INTEGER NOT NULL  -- ms since epoch
    )''');
    await db.execute('''
    CREATE TABLE price_history (
      instrument_id TEXT NOT NULL,
      day           TEXT NOT NULL,      -- YYYY-MM-DD
      price_try     REAL NOT NULL,
      PRIMARY KEY (instrument_id, day)
    )''');
  }

  static Future<void> _createPortfolioTables(DatabaseExecutor db) async {
    await db.execute('''
    CREATE TABLE holdings (
      id            TEXT PRIMARY KEY,
      kind          TEXT NOT NULL,      -- 'market' | 'deposit'
      instrument_id TEXT NOT NULL,
      title         TEXT,               -- fund or company name (funds, stocks)
      bank          TEXT,
      principal     REAL,
      rate_pct      REAL,
      start_date    TEXT,               -- YYYY-MM-DD
      term_days     INTEGER,
      note          TEXT,
      created_at    INTEGER NOT NULL    -- ms since epoch
    )''');
    await db.execute('''
    CREATE TABLE transactions (
      id          TEXT PRIMARY KEY,
      holding_id  TEXT NOT NULL REFERENCES holdings(id) ON DELETE CASCADE,
      date        TEXT NOT NULL,        -- YYYY-MM-DD
      side        TEXT NOT NULL,        -- 'buy' | 'sell'
      quantity    REAL NOT NULL,
      price       REAL NOT NULL,
      fee         REAL NOT NULL DEFAULT 0,
      note        TEXT NOT NULL DEFAULT '',
      created_at  INTEGER NOT NULL      -- ms since epoch
    )''');
    await db.execute('CREATE INDEX transactions_holding ON transactions(holding_id)');
  }

  Future<void> close() => db.close();

  Future<void> saveLatest(Map<String, double> prices, DateTime fetchedAt) async {
    final batch = db.batch();
    prices.forEach(
      (id, price) => batch.insert('price_latest', {
        'instrument_id': id,
        'price_try': price,
        'fetched_at': fetchedAt.millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await batch.commit(noResult: true);
  }

  /// instrumentId → (price, fetchedAt).
  Future<Map<String, ({double price, DateTime fetchedAt})>> loadLatest() async {
    final rows = await db.query('price_latest');
    return {
      for (final r in rows)
        r['instrument_id'] as String: (
          price: r['price_try'] as double,
          fetchedAt: DateTime.fromMillisecondsSinceEpoch(r['fetched_at'] as int),
        ),
    };
  }

  Future<void> saveHistory(String instrumentId, Map<String, double> byDay) async {
    final batch = db.batch();
    byDay.forEach(
      (day, price) => batch.insert('price_history', {
        'instrument_id': instrumentId,
        'day': day,
        'price_try': price,
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await batch.commit(noResult: true);
  }

  /// `YYYY-MM-DD` → price, ascending, optionally from [fromDay].
  Future<Map<String, double>> loadHistory(String instrumentId, {String? fromDay}) async {
    final rows = await db.query(
      'price_history',
      where: fromDay == null ? 'instrument_id = ?' : 'instrument_id = ? AND day >= ?',
      whereArgs: fromDay == null ? [instrumentId] : [instrumentId, fromDay],
      orderBy: 'day ASC',
    );
    return {for (final r in rows) r['day'] as String: r['price_try'] as double};
  }

  /// Called on sign-out (spec §9: local price cache cleared).
  Future<void> clear() async {
    await db.delete('price_latest');
    await db.delete('price_history');
  }
}
