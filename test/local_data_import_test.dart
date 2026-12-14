// Importing the device portfolio into the account on the first sign-in.
import 'dart:async';

import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/local_data_import.dart';
import 'package:birikim/data/repositories/sqlite_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/dashboard_harness.dart';
import 'support/ffi_database.dart';

/// The account as Firestore behaves with the app's rules: writing a
/// transaction again under its id changes createdAt, so it is rejected and
/// the stored one stays; writes can also be held back or rejected.
class _Account extends InMemoryPortfolioRepository {
  _Account({super.holdings});

  final errors = StreamController<Object>.broadcast();

  /// Thrown by [synced], as if the server never answered.
  Object? syncFails;

  /// Reported as rejected after the next transaction write.
  bool rejectNext = false;

  @override
  Stream<Object> get writeErrors => errors.stream;

  @override
  Future<void> addTransaction(String uid, PortfolioTransaction t) async {
    final had = (await watchTransactions(uid).first).any((x) => x.id == t.id);
    if (had) {
      scheduleMicrotask(() => errors.add(StateError('permission-denied')));
      return;
    }
    await super.addTransaction(uid, t);
    if (rejectNext) {
      rejectNext = false;
      scheduleMicrotask(() => errors.add(StateError('permission-denied')));
    }
  }

  @override
  Future<void> synced() async {
    final e = syncFails;
    syncFails = null;
    if (e != null) throw e;
  }
}

/// Loses the first transaction silently, as a rejected write that is
/// rolled back before the error is reported.
class _Dropping extends _Account {
  var _dropped = false;

  @override
  Future<void> addTransaction(String uid, PortfolioTransaction t) async {
    if (!_dropped) {
      _dropped = true;
      return;
    }
    await super.addTransaction(uid, t);
  }
}

InMemoryPortfolioRepository _device() =>
    InMemoryPortfolioRepository(holdings: sampleHoldings, transactions: sampleTransactions);

Future<List<Holding>> _holdings(InMemoryPortfolioRepository r) => r.watchHoldings('elif').first;
Future<List<PortfolioTransaction>> _txs(InMemoryPortfolioRepository r) =>
    r.watchTransactions('elif').first;

/// Instrument (or bank) of each transaction's holding, with its id, so
/// portfolios can be compared whatever the holding ids are.
Future<Set<String>> _shape(InMemoryPortfolioRepository r) async {
  final hs = {for (final h in await _holdings(r)) h.id: h};
  return {
    for (final t in await _txs(r))
      '${t.id} ${switch (hs[t.holdingId]!) {
        MarketHolding(:final instrumentId) => instrumentId,
        DepositHolding(:final bank) => bank,
      }} ${t.quantity}',
  };
}

String _instrumentOf(String holdingId) =>
    (sampleHoldings.firstWhere((h) => h.id == holdingId) as MarketHolding).instrumentId;

void main() {
  test('moves holdings and transactions into the account, then clears the device', () async {
    final device = _device();
    final account = _Account();
    final expected = await _shape(device);

    final n = await LocalDataImport(device: device, account: account).run('elif');

    expect(n, sampleHoldings.length);
    expect(await _shape(account), expected);
    expect((await _holdings(account)).length, sampleHoldings.length);
    expect(await device.watchHoldings('local').first, isEmpty);
    expect(await device.watchTransactions('local').first, isEmpty);
  });

  test('nothing on the device imports nothing', () async {
    final account = _Account();
    final n = await LocalDataImport(
      device: InMemoryPortfolioRepository(),
      account: account,
    ).run('elif');
    expect(n, 0);
    expect(await _holdings(account), isEmpty);
  });

  test('joins the account holding of the same instrument', () async {
    final account = _Account(
      holdings: [const MarketHolding(id: 'mine', instrumentId: 'ceyrek')],
    );
    await LocalDataImport(device: _device(), account: account).run('elif');
    final ceyrek = (await _holdings(account))
        .whereType<MarketHolding>()
        .where((h) => h.instrumentId == 'ceyrek');
    expect(ceyrek.map((h) => h.id), ['mine']);
    final h1 = sampleTransactions.where((t) => t.holdingId == 'h1').map((t) => t.id).toSet();
    expect((await _txs(account)).where((t) => h1.contains(t.id)).map((t) => t.holdingId).toSet(), {
      'mine',
    });
  });

  test('when the server does not confirm, the device keeps its copy; a rerun adds no '
      'duplicates', () async {
    final device = _device();
    final account = _Account()..syncFails = TimeoutException('offline');
    final import = LocalDataImport(device: device, account: account);

    await expectLater(import.run('elif'), throwsA(isA<TimeoutException>()));
    expect(await device.watchHoldings('local').first, sampleHoldings);

    await import.run('elif');
    expect((await _holdings(account)).length, sampleHoldings.length);
    expect((await _txs(account)).length, sampleTransactions.length);
    expect(await device.watchHoldings('local').first, isEmpty);
  });

  test('transactions the account already has are not written again', () async {
    final device = _device();
    final first = sampleTransactions.first;
    final account = _Account(
      holdings: [MarketHolding(id: 'mine', instrumentId: _instrumentOf(first.holdingId))],
    );
    await account.addTransaction('elif', first.copyWith(holdingId: 'mine'));
    final rejected = <Object>[];
    final sub = account.writeErrors.listen(rejected.add);
    addTearDown(sub.cancel);

    await LocalDataImport(device: device, account: account).run('elif');

    expect(rejected, isEmpty);
    expect((await _txs(account)).length, sampleTransactions.length);
    expect(await device.watchHoldings('local').first, isEmpty);
  });

  test('a rejected write keeps the device copy', () async {
    final device = _device();
    final account = _Account()..rejectNext = true;
    await expectLater(
      LocalDataImport(device: device, account: account).run('elif'),
      throwsA(isA<StateError>()),
    );
    expect(await device.watchTransactions('local').first, hasLength(sampleTransactions.length));
  });

  test('a write rolled back before its error arrives keeps the device copy', () async {
    final device = _device();
    final account = _Dropping();
    await expectLater(
      LocalDataImport(device: device, account: account).run('elif'),
      throwsA(isA<StateError>()),
    );
    expect(await device.watchHoldings('local').first, sampleHoldings);
  });

  test('imports from sqflite', () async {
    final dir = await tempDbDir(addTearDown);
    final db = await AppDatabase.open(path: p.join(dir, 'birikim.db'), factory: ffiFactory());
    addTearDown(db.close);
    final sqlite = SqlitePortfolioRepository(
      db,
      seedHoldings: sampleHoldings,
      seedTransactions: sampleTransactions,
    );
    final account = _Account();

    final n = await LocalDataImport(device: sqlite, account: account).run('elif');

    expect(n, sampleHoldings.length);
    expect((await _txs(account)).map((t) => t.id).toSet(), {
      for (final t in sampleTransactions) t.id,
    });
    expect(await sqlite.watchHoldings('local').first, isEmpty);
  });

  test('PortfolioViewModel reports the import once it is done', () async {
    final account = _Account();
    final vm = PortfolioViewModel(
      uid: 'elif',
      portfolio: account,
      prices: FakePriceRepository(samplePrices()),
      inflation: FakeInflationRepository(syntheticTufe()),
      connectivity: FakeConnectivity(),
      localImport: LocalDataImport(device: _device(), account: account),
    );
    addTearDown(vm.dispose);
    expect(await vm.imported.first, sampleHoldings.length);
  });
}
