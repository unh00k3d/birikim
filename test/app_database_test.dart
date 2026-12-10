// Local database schema: a fresh install gets every table, and a database
// from before the portfolio tables (v1) is migrated without losing prices.
import 'package:birikim/data/local/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/ffi_database.dart';

Future<Set<String>> _tables(Database db) async => {
  for (final r in await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
    r['name'] as String,
};

void main() {
  final factory = ffiFactory();

  test('a new database has the price and portfolio tables', () async {
    final path = dbPath(await tempDbDir(addTearDown));
    final db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);

    expect(await db.db.getVersion(), AppDatabase.version);
    expect(
      await _tables(db.db),
      containsAll(['price_latest', 'price_history', 'holdings', 'transactions', 'fund_catalog']),
    );
  });

  test('v1 → current keeps the cached prices and adds the newer tables', () async {
    final path = dbPath(await tempDbDir(addTearDown));
    await createV1Database(factory, path);

    final db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);

    expect(await db.db.getVersion(), AppDatabase.version);
    expect(await _tables(db.db), containsAll(['holdings', 'transactions', 'fund_catalog']));
    expect(await db.loadFundCatalog(), isNull);
    final latest = await db.loadLatest();
    expect(latest['gram']!.price, 5800.5);
    expect(latest['gram']!.fetchedAt, DateTime.fromMillisecondsSinceEpoch(1));
    expect(latest['gram']!.day, isNull);
    expect(await db.loadHistory('gram'), {'2026-10-20': 5700.0});
  });

  test('a cached fund price keeps the day it is for', () async {
    final path = dbPath(await tempDbDir(addTearDown));
    final db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);

    final at = DateTime(2026, 11, 21, 9, 30);
    await db.saveLatest(
      {'fund:KLU': 5.280645, 'gram': 6593.5},
      at,
      days: {'fund:KLU': DateTime.utc(2026, 11, 20)},
    );
    final latest = await db.loadLatest();
    expect(latest['fund:KLU'], (price: 5.280645, fetchedAt: at, day: DateTime.utc(2026, 11, 20)));
    expect(latest['gram']!.day, isNull);
  });

  test('deleting a holding removes its transactions (foreign keys on)', () async {
    final path = dbPath(await tempDbDir(addTearDown));
    final db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);

    await db.db.insert('holdings', {
      'id': 'h1',
      'kind': 'market',
      'instrument_id': 'gram',
      'created_at': 1,
    });
    await db.db.insert('transactions', {
      'id': 't1',
      'holding_id': 'h1',
      'date': '2026-10-20',
      'side': 'buy',
      'quantity': 2.0,
      'price': 5800.0,
      'created_at': 2,
    });
    await db.db.delete('holdings', where: 'id = ?', whereArgs: ['h1']);

    expect(await db.db.query('transactions'), isEmpty);
  });
}
