import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';

/// A cached latest price: when it was fetched and, for funds and stocks,
/// the day it is for (UTC midnight).
typedef LatestPrice = ({double price, DateTime fetchedAt, DateTime? day});

/// Local sqflite database (`birikim.db`): the portfolio (holdings and
/// transactions, used by `SqlitePortfolioRepository`), last known prices
/// (offline use), daily price history (charts) and the TEFAS fund list
/// (search). Schema:
/// docs/06-data-model.md.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  /// v1: price tables. v2: holdings and transactions. v3: the day a
  /// cached fund or stock price is for. v4: the fund list.
  static const version = 4;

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
          await _createFundCatalog(db);
        },
        onUpgrade: (db, oldVersion, _) async {
          // Adds tables and columns only, so the cached prices are kept.
          if (oldVersion < 2) await _createPortfolioTables(db);
          if (oldVersion < 3) {
            await db.execute('ALTER TABLE price_latest ADD COLUMN price_day TEXT');
          }
          if (oldVersion < 4) await _createFundCatalog(db);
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
      fetched_at    INTEGER NOT NULL, -- ms since epoch
      price_day     TEXT              -- YYYY-MM-DD, funds and stocks only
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

  static Future<void> _createFundCatalog(DatabaseExecutor db) => db.execute('''
    CREATE TABLE fund_catalog (
      code       TEXT PRIMARY KEY,
      name       TEXT NOT NULL,
      category   TEXT NOT NULL DEFAULT '',
      fetched_at INTEGER NOT NULL         -- ms since epoch
    )''');

  Future<void> close() => db.close();

  /// Stores the latest [prices], fetched at [fetchedAt]; [days] gives the
  /// day a fund or stock price is for (UTC midnight, see `ListedPrice`).
  Future<void> saveLatest(
    Map<String, double> prices,
    DateTime fetchedAt, {
    Map<String, DateTime> days = const {},
  }) async {
    final batch = db.batch();
    prices.forEach(
      (id, price) => batch.insert('price_latest', {
        'instrument_id': id,
        'price_try': price,
        'fetched_at': fetchedAt.millisecondsSinceEpoch,
        'price_day': days[id] == null ? null : isoDay(days[id]!),
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await batch.commit(noResult: true);
  }

  /// instrumentId → (price, fetchedAt, day the price is for if known).
  Future<Map<String, LatestPrice>> loadLatest() async {
    final rows = await db.query('price_latest');
    return {
      for (final r in rows)
        r['instrument_id'] as String: (
          price: r['price_try'] as double,
          fetchedAt: DateTime.fromMillisecondsSinceEpoch(r['fetched_at'] as int),
          day: switch (r['price_day']) {
            final String d => parseDay(d),
            _ => null,
          },
        ),
    };
  }

  /// Stores daily prices of one instrument. With [replace] false, days
  /// already stored are kept (a download never overwrites a live price).
  Future<void> saveHistory(
    String instrumentId,
    Map<String, double> byDay, {
    bool replace = true,
  }) async {
    final batch = db.batch();
    byDay.forEach(
      (day, price) => batch.insert('price_history', {
        'instrument_id': instrumentId,
        'day': day,
        'price_try': price,
      }, conflictAlgorithm: replace ? ConflictAlgorithm.replace : ConflictAlgorithm.ignore),
    );
    await batch.commit(noResult: true);
  }

  /// Today's price of each instrument in [prices] as its history row for
  /// [day], replacing an earlier one from the same day.
  Future<void> saveDay(String day, Map<String, double> prices) async {
    final batch = db.batch();
    prices.forEach(
      (id, price) => batch.insert('price_history', {
        'instrument_id': id,
        'day': day,
        'price_try': price,
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await batch.commit(noResult: true);
  }

  /// First and last stored day of [instrumentId]'s history before [before]
  /// (`YYYY-MM-DD`), or null if there is none.
  Future<({String first, String last})?> historyRange(
    String instrumentId, {
    required String before,
  }) async {
    final rows = await db.rawQuery(
      'SELECT MIN(day) AS first, MAX(day) AS last FROM price_history '
      'WHERE instrument_id = ? AND day < ?',
      [instrumentId, before],
    );
    final r = rows.single;
    return r['first'] == null ? null : (first: r['first'] as String, last: r['last'] as String);
  }

  /// The stored price of [instrumentId] on [day], or on the nearest earlier
  /// day not before [notBefore] (all `YYYY-MM-DD`), or null.
  Future<({String day, double price})?> priceOnOrBefore(
    String instrumentId,
    String day, {
    required String notBefore,
  }) async {
    final rows = await db.query(
      'price_history',
      columns: ['day', 'price_try'],
      where: 'instrument_id = ? AND day <= ? AND day >= ?',
      whereArgs: [instrumentId, day, notBefore],
      orderBy: 'day DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return (day: rows.single['day'] as String, price: rows.single['price_try'] as double);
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

  /// Replaces the stored fund list with [funds], fetched at [fetchedAt].
  Future<void> saveFundCatalog(List<FundInfo> funds, DateTime fetchedAt) =>
      db.transaction((txn) async {
        await txn.delete('fund_catalog');
        final batch = txn.batch();
        for (final f in funds) {
          batch.insert('fund_catalog', {
            'code': f.code,
            'name': f.title,
            'category': f.category,
            'fetched_at': fetchedAt.millisecondsSinceEpoch,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
      });

  /// The stored fund list (in the order it was saved) and when it was
  /// fetched, or null if none is stored.
  Future<({List<FundInfo> funds, DateTime fetchedAt})?> loadFundCatalog() async {
    final rows = await db.query('fund_catalog', orderBy: 'rowid');
    if (rows.isEmpty) return null;
    return (
      funds: [
        for (final r in rows)
          FundInfo(
            code: r['code'] as String,
            title: r['name'] as String,
            category: r['category'] as String,
          ),
      ],
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        rows.map((r) => r['fetched_at'] as int).reduce(min),
      ),
    );
  }

  /// Called on sign-out (spec §9: local price cache cleared). The fund
  /// list is not the user's data and stays.
  Future<void> clear() async {
    await db.delete('price_latest');
    await db.delete('price_history');
  }
}
