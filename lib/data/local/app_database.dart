import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Local sqflite database: last known prices (offline use) and daily price
/// history (charts). Portfolio data itself is cached by Firestore's offline
/// persistence. Schema: docs/06-data-model.md.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const _version = 1;

  static Future<AppDatabase> open() async {
    final path = p.join(await getDatabasesPath(), 'birikim.db');
    final db = await openDatabase(
      path,
      version: _version,
      onCreate: (db, _) async {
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
      },
    );
    return AppDatabase._(db);
  }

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

  /// Called on sign-out (spec §9: local cache cleared).
  Future<void> clear() async {
    await db.delete('price_latest');
    await db.delete('price_history');
  }
}
