// The sqflite portfolio (stage 4): every holding kind and transaction
// survives a round trip and a restart, streams behave like the in-memory
// repository's, and deleting a holding takes its transactions with it.

import 'package:birikim/core/app_config.dart';
import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/repositories/sqlite_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/ffi_database.dart';

const _uid = 'local';

PortfolioTransaction _tx(
  String id,
  String holdingId, {
  String date = '2026-10-20',
  TxSide side = TxSide.buy,
  double quantity = 1,
  double price = 100,
  double fee = 0,
  String note = '',
}) => PortfolioTransaction(
  id: id,
  holdingId: holdingId,
  date: parseDay(date),
  side: side,
  quantity: quantity,
  price: price,
  fee: fee,
  note: note,
);

DepositHolding _deposit({String id = '', String bank = 'Akbank', String note = ''}) =>
    DepositHolding(
      id: id,
      bank: bank,
      principal: 150000,
      ratePct: 42.5,
      startDate: parseDay('2026-08-15'),
      termDays: 92,
      note: note,
    );

void main() {
  final factory = ffiFactory();
  late String path;

  Future<AppDatabase> open() async {
    final db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);
    return db;
  }

  Future<SqlitePortfolioRepository> repo() async => SqlitePortfolioRepository(await open());

  setUp(() async => path = dbPath(await tempDbDir(addTearDown)));

  group('round trips', () {
    test('market holdings of every kind, with fund and stock titles', () async {
      final r = await repo();
      final ids = <String, String>{};
      for (final id in ['gram', 'ceyrek', 'USD', 'BTC', 'TRY']) {
        ids[id] = await r.addMarketHolding(_uid, id);
      }
      ids['fund:KLU'] = await r.addMarketHolding(
        _uid,
        'fund:KLU',
        title: 'KUVEYT TÜRK PORTFÖY ALTIN KATILIM FONU',
      );
      ids['stock:ASELS'] = await r.addMarketHolding(_uid, 'stock:ASELS');

      final holdings = (await r.watchHoldings(_uid).first).cast<MarketHolding>();
      expect(holdings.map((h) => h.instrumentId), [
        'gram',
        'ceyrek',
        'USD',
        'BTC',
        'TRY',
        'fund:KLU',
        'stock:ASELS',
      ]);
      expect(holdings.map((h) => h.id), ids.values);
      final fund = holdings.firstWhere((h) => h.instrumentId == 'fund:KLU');
      expect(fund.title, 'KUVEYT TÜRK PORTFÖY ALTIN KATILIM FONU');
      expect(holdings.firstWhere((h) => h.instrumentId == 'stock:ASELS').title, isNull);
      expect(holdings.firstWhere((h) => h.instrumentId == 'gram').title, isNull);
    });

    test('a deposit keeps all its terms, and an update replaces them', () async {
      final r = await repo();
      final id = await r.addDeposit(_uid, _deposit(note: 'Vadeli'));

      var d = (await r.watchHoldings(_uid).first).single as DepositHolding;
      expect(d.id, id);
      expect(d.bank, 'Akbank');
      expect(d.principal, 150000);
      expect(d.ratePct, 42.5);
      expect(d.startDate, parseDay('2026-08-15'));
      expect(d.termDays, 92);
      expect(d.note, 'Vadeli');

      await r.updateDeposit(
        _uid,
        DepositHolding(
          id: id,
          bank: 'Garanti',
          principal: 200000.5,
          ratePct: 40,
          startDate: parseDay('2026-09-01'),
          termDays: 32,
        ),
      );
      d = (await r.watchHoldings(_uid).first).single as DepositHolding;
      expect(
        [d.id, d.bank, d.principal, d.ratePct, d.startDate, d.termDays, d.note],
        [id, 'Garanti', 200000.5, 40.0, parseDay('2026-09-01'), 32, ''],
      );
    });

    test('transactions keep every field; createdAt is set on add', () async {
      final r = await repo();
      final h = await r.addMarketHolding(_uid, 'BTC');
      final before = DateTime.now().subtract(const Duration(seconds: 1));
      await r.addTransaction(
        _uid,
        _tx(
          r.newTransactionId(_uid),
          h,
          date: '2025-01-20',
          quantity: 0.01500001,
          price: 3600000.25,
          fee: 150,
          note: 'Borsa',
        ),
      );
      await r.addTransaction(
        _uid,
        _tx(r.newTransactionId(_uid), h, side: TxSide.sell, quantity: 0.005, price: 4000000),
      );

      final txs = await r.watchTransactions(_uid).first;
      expect(txs, hasLength(2));
      final buy = txs.first;
      expect(buy.holdingId, h);
      expect(buy.date, parseDay('2025-01-20'));
      expect(buy.side, TxSide.buy);
      expect(buy.quantity, 0.01500001);
      expect(buy.price, 3600000.25);
      expect(buy.fee, 150);
      expect(buy.note, 'Borsa');
      expect(buy.pendingSync, isFalse);
      expect(buy.createdAt!.isAfter(before), isTrue);
      expect(txs.last.side, TxSide.sell);
      expect(txs.last.fee, 0);
      expect(txs.last.note, '');
    });

    test('updating a transaction keeps its creation time', () async {
      final r = await repo();
      final h = await r.addMarketHolding(_uid, 'gram');
      final id = r.newTransactionId(_uid);
      await r.addTransaction(_uid, _tx(id, h, quantity: 2, price: 5000));
      final added = (await r.watchTransactions(_uid).first).single;

      await r.updateTransaction(
        _uid,
        added.copyWith(quantity: 3, price: 5100, note: 'Kuyumcu', date: parseDay('2026-10-01')),
      );
      final updated = (await r.watchTransactions(_uid).first).single;
      expect(updated.id, id);
      expect(updated.quantity, 3);
      expect(updated.price, 5100);
      expect(updated.note, 'Kuyumcu');
      expect(updated.date, parseDay('2026-10-01'));
      expect(updated.createdAt, added.createdAt);
    });

    test('a transaction delete removes only that transaction', () async {
      final r = await repo();
      final h = await r.addMarketHolding(_uid, 'gram');
      await r.addTransaction(_uid, _tx('t1', h));
      await r.addTransaction(_uid, _tx('t2', h));
      await r.deleteTransaction(_uid, 't1');
      expect((await r.watchTransactions(_uid).first).map((t) => t.id), ['t2']);
    });
  });

  group('ordering', () {
    test('holdings and transactions come back in the order they were added', () async {
      final r = await repo();
      final a = await r.addMarketHolding(_uid, 'USD');
      final b = await r.addDeposit(_uid, _deposit());
      final c = await r.addMarketHolding(_uid, 'EUR');
      expect((await r.watchHoldings(_uid).first).map((h) => h.id), [a, b, c]);

      // Same millisecond: rowid breaks the tie.
      for (final id in ['t3', 't1', 't2']) {
        await r.addTransaction(_uid, _tx(id, a));
      }
      expect((await r.watchTransactions(_uid).first).map((t) => t.id), ['t3', 't1', 't2']);
    });

    test('ids are unique', () async {
      final r = await repo();
      final ids = {for (var i = 0; i < 200; i++) r.newTransactionId(_uid)};
      expect(ids, hasLength(200));
    });
  });

  group('streams', () {
    test('emit the current rows at once, then after every write', () async {
      final r = await repo();
      final holdings = <List<Holding>>[];
      final txs = <List<PortfolioTransaction>>[];
      final s1 = r.watchHoldings(_uid).listen(holdings.add);
      final s2 = r.watchTransactions(_uid).listen(txs.add);
      addTearDown(s1.cancel);
      addTearDown(s2.cancel);
      await pumpEventQueue();
      expect(holdings, [isEmpty]);
      expect(txs, [isEmpty]);

      final h = await r.addMarketHolding(_uid, 'gram');
      await pumpEventQueue();
      expect(holdings.last.map((x) => x.id), [h]);

      await r.addTransaction(_uid, _tx('t1', h));
      await pumpEventQueue();
      expect(txs.last.map((t) => t.id), ['t1']);

      await r.updateTransaction(_uid, _tx('t1', h, quantity: 5));
      await pumpEventQueue();
      expect(txs.last.single.quantity, 5);

      final d = await r.addDeposit(_uid, _deposit());
      await r.updateDeposit(_uid, _deposit(id: d, bank: 'Garanti'));
      await pumpEventQueue();
      expect((holdings.last.last as DepositHolding).bank, 'Garanti');

      await r.deleteTransaction(_uid, 't1');
      await pumpEventQueue();
      expect(txs.last, isEmpty);

      await r.deleteHolding(_uid, h);
      await r.deleteAllUserData(_uid);
      await pumpEventQueue();
      expect(holdings.last, isEmpty);
    });

    test('writes not awaited by the caller end in the right state', () async {
      final r = await repo();
      final h = await r.addMarketHolding(_uid, 'gram');
      final seen = <List<PortfolioTransaction>>[];
      final sub = r.watchTransactions(_uid).listen(seen.add);
      addTearDown(sub.cancel);

      final writes = [
        for (var i = 0; i < 10; i++) r.addTransaction(_uid, _tx('t$i', h, quantity: i + 1)),
        r.updateTransaction(_uid, _tx('t0', h, quantity: 99)),
        r.deleteTransaction(_uid, 't9'),
      ];
      await Future.wait(writes);
      await pumpEventQueue();

      final last = seen.last;
      expect(last, hasLength(9));
      expect(last.first.quantity, 99);
      expect(last.any((t) => t.id == 't9'), isFalse);
    });

    test('a later listener gets the current rows too', () async {
      final r = await repo();
      await r.addMarketHolding(_uid, 'gram');
      await r.watchHoldings(_uid).first;
      expect(await r.watchHoldings(_uid).first, hasLength(1));
    });

    test('a failed transaction write is reported on writeErrors', () async {
      final r = await repo();
      final errors = <Object>[];
      final sub = r.writeErrors.listen(errors.add);
      addTearDown(sub.cancel);

      // No such holding: the foreign key rejects it.
      await r.addTransaction(_uid, _tx('t1', 'missing'));
      await pumpEventQueue();

      expect(errors, hasLength(1));
      expect(await r.watchTransactions(_uid).first, isEmpty);
    });
  });

  group('deletes', () {
    test('deleting a holding deletes its transactions, not others', () async {
      final r = await repo();
      final gold = await r.addMarketHolding(_uid, 'gram');
      final usd = await r.addMarketHolding(_uid, 'USD');
      await r.addTransaction(_uid, _tx('g1', gold));
      await r.addTransaction(_uid, _tx('g2', gold, side: TxSide.sell));
      await r.addTransaction(_uid, _tx('u1', usd));

      await r.deleteHolding(_uid, gold);

      expect((await r.watchHoldings(_uid).first).map((h) => h.id), [usd]);
      expect((await r.watchTransactions(_uid).first).map((t) => t.id), ['u1']);
    });

    test('a failed holding delete is reported on writeErrors and rolled back', () async {
      final db = await open();
      final r = SqlitePortfolioRepository(db);
      final gold = await r.addMarketHolding(_uid, 'gram');
      await r.addTransaction(_uid, _tx('g1', gold));
      await db.db.execute(
        "CREATE TRIGGER no_delete BEFORE DELETE ON holdings BEGIN SELECT RAISE(ABORT, 'x'); END",
      );
      final errors = <Object>[];
      final sub = r.writeErrors.listen(errors.add);
      addTearDown(sub.cancel);

      // Not awaited by the screen: it must not throw.
      await r.deleteHolding(_uid, gold);
      await pumpEventQueue();

      expect(errors, hasLength(1));
      expect((await r.watchHoldings(_uid).first).map((h) => h.id), [gold]);
      expect((await r.watchTransactions(_uid).first).map((t) => t.id), ['g1']);
    });

    test('deleteAllUserData empties the portfolio but keeps prices', () async {
      final db = await open();
      final r = SqlitePortfolioRepository(db);
      await db.saveLatest({'gram': 5800}, DateTime(2026, 10, 21));
      final h = await r.addMarketHolding(_uid, 'gram');
      await r.addTransaction(_uid, _tx('t1', h));
      await r.addDeposit(_uid, _deposit());

      await r.deleteAllUserData(_uid);

      expect(await r.watchHoldings(_uid).first, isEmpty);
      expect(await r.watchTransactions(_uid).first, isEmpty);
      expect((await db.loadLatest())['gram']!.price, 5800);
    });
  });

  group('persistence', () {
    test('reopening the database keeps the portfolio', () async {
      final db1 = await AppDatabase.open(path: path, factory: factory);
      final r1 = SqlitePortfolioRepository(db1);
      final gold = await r1.addMarketHolding(_uid, 'gram');
      final fund = await r1.addMarketHolding(_uid, 'fund:KLU', title: 'ALTIN KATILIM FONU');
      final dep = await r1.addDeposit(_uid, _deposit(note: 'Not'));
      await r1.addTransaction(_uid, _tx('t1', gold, quantity: 10, price: 2950, note: 'Banka'));
      await r1.addTransaction(_uid, _tx('t2', fund, quantity: 1234.5678, price: 1.2345));
      final before = await r1.watchTransactions(_uid).first;
      await db1.close();

      final r2 = await repo();
      final holdings = await r2.watchHoldings(_uid).first;
      expect(holdings.map((h) => h.id), [gold, fund, dep]);
      expect((holdings[1] as MarketHolding).title, 'ALTIN KATILIM FONU');
      expect((holdings[2] as DepositHolding).note, 'Not');
      final txs = await r2.watchTransactions(_uid).first;
      expect(txs.map((t) => (t.id, t.quantity, t.price, t.note, t.createdAt)), [
        for (final t in before) (t.id, t.quantity, t.price, t.note, t.createdAt),
      ]);
    });

    test('a v1 database is migrated and then stores the portfolio', () async {
      await createV1Database(factory, path);
      final db = await open();
      final r = SqlitePortfolioRepository(db);
      final h = await r.addMarketHolding(_uid, 'gram');
      await r.addTransaction(_uid, _tx('t1', h));

      expect((await r.watchHoldings(_uid).first).single.id, h);
      expect((await r.watchTransactions(_uid).first).single.id, 't1');
      expect((await db.loadLatest())['gram']!.price, 5800.5);
      expect(await db.loadHistory('gram'), {'2026-10-20': 5700.0});
    });
  });

  group('sample seed', () {
    test('goes into an empty database once, with the design order', () async {
      final r1 = SqlitePortfolioRepository(
        await open(),
        seedHoldings: sampleHoldings,
        seedTransactions: sampleTransactions,
      );
      final holdings = await r1.watchHoldings(_uid).first;
      expect(holdings.map((h) => h.id), sampleHoldings.map((h) => h.id));
      final txs = await r1.watchTransactions(_uid).first;
      expect(txs.map((t) => t.id), sampleTransactions.map((t) => t.id));
      expect(txs.first.note, 'Kuyumcu');

      // A second start with the seed doesn't add it again.
      final r2 = SqlitePortfolioRepository(
        await open(),
        seedHoldings: sampleHoldings,
        seedTransactions: sampleTransactions,
      );
      expect(await r2.watchHoldings(_uid).first, hasLength(sampleHoldings.length));
      expect(await r2.watchTransactions(_uid).first, hasLength(sampleTransactions.length));
    });

    test('is off for sqlite unless SEED_SAMPLE is passed', () {
      expect(AppConfig.seedSample, isTrue); // memory backend default
      expect(AppConfig.seedSampleIntoSqlite, isFalse);
    });

    test('never mixes into a portfolio that has data', () async {
      final db = await open();
      final own = await SqlitePortfolioRepository(db).addMarketHolding(_uid, 'USD');
      final r = SqlitePortfolioRepository(
        db,
        seedHoldings: sampleHoldings,
        seedTransactions: sampleTransactions,
      );
      expect((await r.watchHoldings(_uid).first).map((h) => h.id), [own]);
      expect(await r.watchTransactions(_uid).first, isEmpty);
    });
  });

  test('the database rejects a transaction without a holding', () async {
    final db = await open();
    expect(
      () => db.db.insert('transactions', {
        'id': 't1',
        'holding_id': 'nope',
        'date': '2026-10-20',
        'side': 'buy',
        'quantity': 1.0,
        'price': 1.0,
        'created_at': 1,
      }),
      throwsA(isA<DatabaseException>()),
    );
  });
}
