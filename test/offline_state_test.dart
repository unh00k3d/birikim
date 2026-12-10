// Offline state (US-2.10): the dashboard chip and S5's note while there is
// no connection, saving offline, and one price refresh on reconnection.
import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/sqlite_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/status_chip.dart' as chip;
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';
import 'support/ffi_database.dart';
import 'support/transaction_form_harness.dart';

const _localNote = 'Çevrimdışısınız. İşlem kaydedilir.';
const _syncNote =
    'Çevrimdışısınız. İşlem kaydedilir ve bağlantı gelince otomatik senkronize edilir.';

/// A portfolio whose writes go to a server later, like Firestore's.
class _SyncingRepo extends InMemoryPortfolioRepository {
  _SyncingRepo() : super(holdings: sampleHoldings, transactions: sampleTransactions);

  @override
  bool get syncsWithServer => true;
}

PriceSnapshot _cachedAt(DateTime at) =>
    PriceSnapshot(prices: SamplePriceRepository.prices, asOf: at);

void main() {
  group('reconnection', () {
    PortfolioViewModel newViewModel(FakePriceRepository prices, FakeConnectivity net) {
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: InMemoryPortfolioRepository(
          holdings: sampleHoldings,
          transactions: sampleTransactions,
        ),
        prices: prices,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: net,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    test('starting offline shows the cached prices and fetches nothing', () async {
      final repo = FakePriceRepository(samplePrices(), cached: _cachedAt(DateTime(2026, 10, 20)));
      final vm = newViewModel(repo, FakeConnectivity(offline: true));
      await pumpEventQueue();
      expect(vm.status, PriceStatus.offline);
      expect(vm.hasPrices, isTrue);
      expect(repo.refreshCount, 0);
    });

    test('coming back online refreshes the prices once and clears the state', () async {
      final repo = FakePriceRepository(samplePrices(), cached: _cachedAt(DateTime(2026, 10, 20)));
      final net = FakeConnectivity(offline: true);
      final vm = newViewModel(repo, net);
      await pumpEventQueue();

      net.change(offline: false, results: [ConnectivityResult.mobile]);
      // A second network joining is no second reconnection.
      net.change(offline: false, results: [ConnectivityResult.mobile, ConnectivityResult.wifi]);
      await pumpEventQueue();
      expect(repo.refreshCount, 1);
      expect(vm.status, PriceStatus.live);
      expect(vm.priceSnapshot.asOf, repo.snapshot.asOf);
    });

    test('a change between online networks does not refresh', () async {
      final repo = FakePriceRepository(samplePrices());
      final net = FakeConnectivity();
      newViewModel(repo, net);
      await pumpEventQueue();
      expect(repo.refreshCount, 1); // app start

      net.change(offline: false, results: [ConnectivityResult.mobile]);
      await pumpEventQueue();
      expect(repo.refreshCount, 1);
    });

    test('going offline and back refreshes again', () async {
      final repo = FakePriceRepository(samplePrices());
      final net = FakeConnectivity();
      final vm = newViewModel(repo, net);
      await pumpEventQueue();

      net.change(offline: true);
      await pumpEventQueue();
      expect(vm.status, PriceStatus.offline);
      expect(await vm.refreshPrices(), RefreshOutcome.offline);

      net.change(offline: false);
      await pumpEventQueue();
      expect(repo.refreshCount, 2);
      expect(vm.status, PriceStatus.live);
    });

    testWidgets('the dashboard chip turns live on reconnection, without a toast', (tester) async {
      final repo = FakePriceRepository(
        samplePrices(),
        cached: _cachedAt(DateTime(2026, 10, 20, 18, 40)),
      );
      final net = FakeConnectivity(offline: true);
      await pumpDashboard(tester, priceRepository: repo, connectivity: net);
      expect(
        find.text('Çevrimdışı · kayıtlı veriler · Fiyatlar: 20.10.2026 18:40'),
        findsOneWidget,
      );

      net.change(offline: false);
      await tester.pumpAndSettle();
      expect(
        tester.widget<chip.StatusChip>(find.byType(chip.StatusChip)).status,
        chip.PriceStatus.live,
      );
      expect(find.textContaining('canlı'), findsOneWidget);
      expect(find.text('Fiyatlar güncellendi.'), findsNothing);
      expect(repo.refreshCount, 1);
    });

    testWidgets('the offline chip works in dark theme too', (tester) async {
      final repo = FakePriceRepository(
        samplePrices(),
        cached: _cachedAt(DateTime(2026, 10, 20, 18, 40)),
      );
      await pumpDashboard(
        tester,
        priceRepository: repo,
        offline: true,
        brightness: Brightness.dark,
      );
      expect(
        tester.widget<chip.StatusChip>(find.byType(chip.StatusChip)).status,
        chip.PriceStatus.offline,
      );
    });
  });

  group('S5 offline note', () {
    const args = TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1');

    testWidgets('says the transaction is saved, and goes away online', (tester) async {
      final offline = ValueNotifier(true);
      await pumpTransactionForm(tester, args, offline: offline);
      expect(find.text(_localNote), findsOneWidget);
      expect(find.text(_syncNote), findsNothing);

      offline.value = false;
      await tester.pump();
      expect(find.text(_localNote), findsNothing);
    });

    testWidgets('appears when the connection drops while the form is open', (tester) async {
      final offline = ValueNotifier(false);
      await pumpTransactionForm(tester, args, offline: offline, brightness: Brightness.dark);
      expect(find.text(_localNote), findsNothing);

      offline.value = true;
      await tester.pump();
      expect(find.text(_localNote), findsOneWidget);
    });

    testWidgets('a syncing backend promises the sync on reconnection', (tester) async {
      await pumpTransactionForm(
        tester,
        args,
        offline: ValueNotifier(true),
        repository: _SyncingRepo(),
      );
      expect(find.text(_syncNote), findsOneWidget);
    });

    testWidgets('saving offline goes through to S3', (tester) async {
      final h = await pumpTransactionForm(tester, args, offline: ValueNotifier(true));
      await enterField(tester, 'Miktar (adet)', '1');
      await tapSave(tester);
      expect(find.text('S3:h1'), findsOneWidget);
      expect(
        h.transactionsOf('h1'),
        hasLength(sampleTransactions.where((t) => t.holdingId == 'h1').length + 1),
      );
      await waitForToast(tester);
    });
  });

  group('sqlite backend offline', () {
    final factory = ffiFactory();

    test('a transaction saved offline is kept across a restart', () async {
      final path = dbPath(await tempDbDir(addTearDown));
      final db = await AppDatabase.open(path: path, factory: factory);
      final repo = SqlitePortfolioRepository(db);
      final net = FakeConnectivity(offline: true);
      final portfolio = PortfolioViewModel(
        uid: 'local',
        portfolio: repo,
        prices: FakePriceRepository(samplePrices(), cached: _cachedAt(DateTime(2026, 10, 20))),
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: net,
      );
      await pumpEventQueue();
      expect(portfolio.status, PriceStatus.offline);

      final form = TransactionFormViewModel(
        uid: 'local',
        args: const TransactionFormArgs(instrumentId: 'gram'),
        repository: repo,
        existing: const [],
        marketPriceOn: (id, _) => portfolio.priceSnapshot[id],
        prices: portfolio,
        isOffline: () => portfolio.offline,
      )..setQuantity('2');
      expect(form.offlineNote, _localNote);
      expect(form.price, SamplePriceRepository.prices['gram']);
      final saved = await form.save();
      expect(saved, isNotNull);
      await pumpEventQueue();
      expect(portfolio.holdings.whereType<MarketHolding>().map((h) => h.instrumentId), ['gram']);
      expect(portfolio.transactions.single.quantity, 2);
      expect(portfolio.transactions.single.date, dayOnly(DateTime.now()));
      form.dispose();
      portfolio.dispose();
      await db.close();

      final db2 = await AppDatabase.open(path: path, factory: factory);
      addTearDown(db2.close);
      final reopened = SqlitePortfolioRepository(db2);
      final txs = await reopened.watchTransactions('local').first;
      expect(txs.single.id, saved!.transactionId);
      expect(txs.single.holdingId, saved.holdingId);
    });
  });
}
