import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// sqflite on the test machine (desktop SQLite through ffi). Use plain
/// `test()`, not `testWidgets`: database calls never finish under fake async.
DatabaseFactory ffiFactory() {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate;
}

/// A fresh temporary folder for database files, deleted after the test.
Future<String> tempDbDir(void Function(void Function()) addTearDown) async {
  final dir = await Directory.systemTemp.createTemp('birikim_db_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir.path;
}

/// Creates a database with the version-1 schema (price tables only), as
/// shipped before the portfolio moved to sqflite.
Future<void> createV1Database(DatabaseFactory factory, String path) async {
  final db = await factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
        CREATE TABLE price_latest (
          instrument_id TEXT PRIMARY KEY,
          price_try     REAL NOT NULL,
          fetched_at    INTEGER NOT NULL
        )''');
        await db.execute('''
        CREATE TABLE price_history (
          instrument_id TEXT NOT NULL,
          day           TEXT NOT NULL,
          price_try     REAL NOT NULL,
          PRIMARY KEY (instrument_id, day)
        )''');
      },
    ),
  );
  await db.insert('price_latest', {'instrument_id': 'gram', 'price_try': 5800.5, 'fetched_at': 1});
  await db.insert('price_history', {
    'instrument_id': 'gram',
    'day': '2026-10-20',
    'price_try': 5700.0,
  });
  await db.close();
}

String dbPath(String dir) => p.join(dir, 'birikim.db');
