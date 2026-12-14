import 'dart:async';
import 'dart:developer';
import 'dart:math' show Random;

import 'package:sqflite/sqflite.dart';

import '../../domain/models/day.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../local/app_database.dart';
import 'portfolio_repository.dart';

/// Stage 4 storage: the portfolio in the device's sqflite database
/// (`holdings` and `transactions`, docs/06-data-model.md), so it survives
/// restarts. Single user, so `uid` is ignored.
///
/// Streams behave like `InMemoryPortfolioRepository`'s: the current rows
/// at once, then again after every write.
///
/// Holdings are created with awaited calls, so their errors reach the
/// caller. Transaction writes, deposit edits and holding deletes are not
/// awaited by the screens (they must not wait for a server in stage 5); if
/// one of them fails here, SQLite has rolled it back, and it is reported
/// on [writeErrors] instead of as an uncaught error.
class SqlitePortfolioRepository implements PortfolioRepository {
  /// [seedHoldings] and [seedTransactions] are written once, only into an
  /// empty database (SEED_SAMPLE).
  SqlitePortfolioRepository(
    this._database, {
    List<Holding> seedHoldings = const [],
    List<PortfolioTransaction> seedTransactions = const [],
  }) {
    _ready = _seed(seedHoldings, seedTransactions);
  }

  final AppDatabase _database;
  late final Future<void> _ready;
  final _changes = StreamController<void>.broadcast();
  final _errors = StreamController<Object>.broadcast();
  final _random = Random();
  var _nextId = 0;

  Database get _db => _database.db;

  String _id(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}_${_nextId++}_${_random.nextInt(1 << 20)}';

  int get _now => DateTime.now().millisecondsSinceEpoch;

  Future<void> _seed(List<Holding> holdings, List<PortfolioTransaction> txs) async {
    if (holdings.isEmpty && txs.isEmpty) return;
    await _db.transaction((db) async {
      final count = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM holdings'));
      if (count != 0) return;
      var order = 0;
      for (final h in holdings) {
        await db.insert('holdings', _holdingRow(h, createdAt: ++order));
      }
      for (final t in txs) {
        await db.insert(
          'transactions',
          _txRow(t, createdAt: t.createdAt?.millisecondsSinceEpoch ?? ++order),
        );
      }
    });
  }

  /// Emits the current rows on listen, then after every change. Subscribes
  /// to changes synchronously on listen, so no update can slip through, and
  /// reads one at a time, so a slow read never overtakes a newer one.
  Stream<T> _watch<T>(Future<T> Function() read) {
    StreamSubscription<void>? sub;
    late final StreamController<T> c;
    var dirty = false;
    var reading = false;

    Future<void> pump() async {
      dirty = true;
      if (reading) return;
      reading = true;
      try {
        while (dirty && !c.isClosed) {
          dirty = false;
          await _ready;
          final value = await read();
          if (!c.isClosed) c.add(value);
        }
      } catch (e, s) {
        if (!c.isClosed) c.addError(e, s);
      } finally {
        reading = false;
      }
    }

    c = StreamController<T>(
      onListen: () {
        sub = _changes.stream.listen((_) => pump());
        pump();
      },
      onCancel: () async {
        await sub?.cancel();
        await c.close();
      },
    );
    return c.stream;
  }

  void _changed() => _changes.add(null);

  /// Runs [write], then tells the watchers. A failure is logged and
  /// reported on [writeErrors].
  Future<void> _reported(String what, Future<void> Function() write) async {
    try {
      await _ready;
      await write();
    } catch (e, s) {
      log('$what failed', error: e, stackTrace: s);
      _errors.add(e);
    }
    _changed();
  }

  @override
  Stream<Object> get writeErrors => _errors.stream;

  @override
  bool get syncsWithServer => false;

  @override
  Stream<List<Holding>> watchHoldings(String uid) => _watch(() async {
    final rows = await _db.query('holdings', orderBy: 'created_at, rowid');
    return List.unmodifiable(rows.map(_holdingFromRow));
  });

  @override
  Stream<List<PortfolioTransaction>> watchTransactions(String uid) => _watch(() async {
    final rows = await _db.query('transactions', orderBy: 'created_at, rowid');
    return List.unmodifiable(rows.map(_txFromRow));
  });

  @override
  Future<String> addMarketHolding(String uid, String instrumentId, {String? title}) async {
    await _ready;
    final h = MarketHolding(id: _id('h'), instrumentId: instrumentId, title: title);
    await _db.insert('holdings', _holdingRow(h, createdAt: _now));
    _changed();
    return h.id;
  }

  @override
  Future<String> addDeposit(String uid, DepositHolding d) async {
    await _ready;
    final id = _id('h');
    await _db.insert('holdings', _holdingRow(d, id: id, createdAt: _now));
    _changed();
    return id;
  }

  @override
  Future<void> updateDeposit(String uid, DepositHolding d) => _reported('updateDeposit', () async {
    final row = _holdingRow(d, createdAt: 0)..remove('created_at');
    await _db.update('holdings', row, where: 'id = ?', whereArgs: [d.id]);
  });

  /// Deletes the holding and its transactions in one SQLite transaction.
  @override
  Future<void> deleteHolding(String uid, String holdingId) => _reported(
    'deleteHolding',
    () => _db.transaction((db) async {
      await db.delete('transactions', where: 'holding_id = ?', whereArgs: [holdingId]);
      await db.delete('holdings', where: 'id = ?', whereArgs: [holdingId]);
    }),
  );

  @override
  String newTransactionId(String uid) => _id('t');

  @override
  Future<void> addTransaction(String uid, PortfolioTransaction t) =>
      _reported('addTransaction', () => _db.insert('transactions', _txRow(t, createdAt: _now)));

  /// Keeps the original `created_at`, which orders same-day transactions.
  @override
  Future<void> updateTransaction(String uid, PortfolioTransaction t) =>
      _reported('updateTransaction', () async {
        final row = _txRow(t, createdAt: 0)..remove('created_at');
        await _db.update('transactions', row, where: 'id = ?', whereArgs: [t.id]);
      });

  @override
  Future<void> deleteTransaction(String uid, String txId) => _reported(
    'deleteTransaction',
    () => _db.delete('transactions', where: 'id = ?', whereArgs: [txId]),
  );

  @override
  Future<void> synced() async {}

  @override
  Future<void> deleteAllUserData(String uid) async {
    await _ready;
    await _db.transaction((db) async {
      await db.delete('transactions');
      await db.delete('holdings');
    });
    _changed();
  }
}

Map<String, Object?> _holdingRow(Holding h, {String? id, required int createdAt}) => switch (h) {
  MarketHolding() => {
    'id': id ?? h.id,
    'kind': 'market',
    'instrument_id': h.instrumentId,
    'title': h.title,
    'created_at': createdAt,
  },
  DepositHolding() => {
    'id': id ?? h.id,
    'kind': 'deposit',
    'instrument_id': depositInstrumentId,
    'bank': h.bank,
    'principal': h.principal,
    'rate_pct': h.ratePct,
    'start_date': isoDay(h.startDate),
    'term_days': h.termDays,
    'note': h.note,
    'created_at': createdAt,
  },
};

Holding _holdingFromRow(Map<String, Object?> r) => switch (r['kind']) {
  'deposit' => DepositHolding(
    id: r['id'] as String,
    bank: r['bank'] as String,
    principal: (r['principal'] as num).toDouble(),
    ratePct: (r['rate_pct'] as num).toDouble(),
    startDate: parseDay(r['start_date'] as String),
    termDays: (r['term_days'] as num).toInt(),
    note: r['note'] as String? ?? '',
  ),
  _ => MarketHolding(
    id: r['id'] as String,
    instrumentId: r['instrument_id'] as String,
    title: r['title'] as String?,
  ),
};

Map<String, Object?> _txRow(PortfolioTransaction t, {required int createdAt}) => {
  'id': t.id,
  'holding_id': t.holdingId,
  'date': isoDay(t.date),
  'side': t.side.name,
  'quantity': t.quantity,
  'price': t.price,
  'fee': t.fee,
  'note': t.note,
  'created_at': createdAt,
};

PortfolioTransaction _txFromRow(Map<String, Object?> r) => PortfolioTransaction(
  id: r['id'] as String,
  holdingId: r['holding_id'] as String,
  date: parseDay(r['date'] as String),
  side: TxSide.values.byName(r['side'] as String),
  quantity: (r['quantity'] as num).toDouble(),
  price: (r['price'] as num).toDouble(),
  fee: (r['fee'] as num).toDouble(),
  note: r['note'] as String,
  createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
);
