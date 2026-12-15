// PortfolioViewModel's price refresh outside any widget (US-2.5).
import 'dart:async';

import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/domain/models/chart_range.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

PortfolioViewModel newViewModel(FakePriceRepository prices, {bool offline = false}) =>
    PortfolioViewModel(
      uid: 'local',
      portfolio: InMemoryPortfolioRepository(
        holdings: sampleHoldings,
        transactions: sampleTransactions,
      ),
      prices: prices,
      inflation: FakeInflationRepository(syntheticTufe()),
      connectivity: FakeConnectivity(offline: offline),
    );

void main() {
  test('a refresh that finishes after dispose is ignored', () async {
    final repo = FakePriceRepository(samplePrices())..pending = Completer();
    final vm = newViewModel(repo);
    await pumpEventQueue();
    expect(vm.refreshing, isTrue);

    vm.dispose();
    repo.pending!.complete(samplePrices()); // used to notify a disposed notifier
    await pumpEventQueue();
  });

  test('refreshes started together share one fetch', () async {
    final repo = FakePriceRepository(samplePrices());
    final vm = newViewModel(repo);
    addTearDown(vm.dispose);
    await pumpEventQueue();
    expect(repo.refreshCount, 1);

    repo.pending = Completer();
    final a = vm.refreshPrices();
    final b = vm.refreshPrices();
    expect(identical(a, b), isTrue);
    repo.pending!.complete(samplePrices());
    expect(await a, RefreshOutcome.updated);
    expect(repo.refreshCount, 2);
  });

  test('a throwing repository leaves the old prices and ends the refresh', () async {
    final repo = FakePriceRepository(samplePrices());
    final vm = newViewModel(repo);
    addTearDown(vm.dispose);
    await pumpEventQueue();
    final before = vm.priceSnapshot;

    repo.pending = Completer()..completeError(StateError('boom'));
    expect(await vm.refreshPrices(), RefreshOutcome.failed);
    expect(vm.refreshing, isFalse);
    expect(vm.priceSnapshot, same(before));
  });

  test('a stock priced on its own keeps its price through a refresh', () async {
    final repo = FakePriceRepository(samplePrices());
    final vm = newViewModel(repo);
    addTearDown(vm.dispose);
    await pumpEventQueue();
    final day = DateTime.utc(2026, 11, 20);

    // A refresh is already running when S4's ticker check prices SAHOL.
    repo.pending = Completer();
    final refreshed = vm.refreshPrices();
    vm.addListedPrices({'stock:SAHOL': ListedPrice(95.4, day)});
    expect(vm.priceSnapshot['stock:SAHOL'], 95.4);
    repo.pending!.complete(samplePrices());
    await refreshed;
    expect(repo.lastListed, isNot(contains('stock:SAHOL')));
    expect(vm.priceSnapshot['stock:SAHOL'], 95.4);
    expect(vm.priceSnapshot.priceDays['stock:SAHOL'], day);

    // And through the next one.
    repo.pending = null;
    await vm.refreshPrices();
    expect(vm.priceSnapshot['stock:SAHOL'], 95.4);
  });

  group('price history (US-7.2)', () {
    test('is synced in the background after a refresh with live prices', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = newViewModel(repo);
      addTearDown(vm.dispose);
      await vm.refreshPrices();
      expect(repo.historySyncs, greaterThan(0));
    });

    test('includes held funds and stocks and ones picked on S4', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: InMemoryPortfolioRepository(
          holdings: [
            ...sampleHoldings,
            const MarketHolding(id: 'f1', instrumentId: 'fund:KLU'),
            const MarketHolding(id: 's1', instrumentId: 'stock:ASELS'),
          ],
          transactions: sampleTransactions,
        ),
        prices: repo,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: FakeConnectivity(),
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();
      vm.watchPrice('stock:THYAO');
      await vm.refreshPrices();
      expect(repo.historyListed, {'fund:KLU', 'stock:ASELS', 'stock:THYAO'});
    });

    test('a fund picked on S4 gets its history at once, and S5 is told', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = newViewModel(repo);
      addTearDown(vm.dispose);
      await vm.refreshPrices();
      var notified = 0;
      vm.addListener(() => notified++);

      repo.historyPending = Completer();
      vm.watchPrice('fund:MAC');
      expect(repo.historyListed, {'fund:MAC'});
      expect(repo.historyCatalogue, isFalse);
      await pumpEventQueue();
      final before = notified;
      repo.historyPending!.complete();
      await pumpEventQueue();
      expect(notified, greaterThan(before));
    });

    test('is not synced when every price failed', () async {
      final failed = samplePrices();
      final repo = FakePriceRepository(samplePrices(failed: failed.prices.keys.toSet()));
      final vm = newViewModel(repo);
      addTearDown(vm.dispose);
      await vm.refreshPrices();
      expect(repo.historySyncs, 0);
    });

    test('is not synced offline', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = newViewModel(repo, offline: true);
      addTearDown(vm.dispose);
      await Future<void>.delayed(Duration.zero); // connectivity checked
      expect(await vm.refreshPrices(), RefreshOutcome.offline);
      expect(repo.historySyncs, 0);
    });
  });

  group('value series (US-2.6)', () {
    test('ends at the dashboard total and is memoised until data changes', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = newViewModel(repo);
      addTearDown(vm.dispose);
      await pumpEventQueue();

      final s = vm.valueSeries(ChartRange.all, DisplayUnit.tryLira, real: false);
      expect(s.canDraw, isTrue);
      expect(s.points.last.value, closeTo(vm.summary!.totalValue, 1e-6));
      expect(s.points.last.netInvested, closeTo(vm.summary!.netInvested, 1e-6));
      expect(vm.valueSeries(ChartRange.all, DisplayUnit.tryLira, real: false), same(s));
      expect(vm.valueSeries(ChartRange.month1, DisplayUnit.tryLira, real: false), isNot(same(s)));

      await vm.refreshPrices();
      expect(vm.valueSeries(ChartRange.all, DisplayUnit.tryLira, real: false), isNot(same(s)));
    });

    test('reads the stored history, again after a download', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = newViewModel(repo);
      addTearDown(vm.dispose);
      await pumpEventQueue();
      expect(repo.historyReads, greaterThan(0));
      final yesterday = dayOnly(DateTime.now()).subtract(const Duration(days: 1));
      final before = vm.valueSeries(ChartRange.month1, DisplayUnit.tryLira, real: false);

      // A download stores yesterday's dollar rate at twice today's.
      repo.histories = {
        'USD': {isoDay(yesterday): SamplePriceRepository.prices['USD']! * 2},
      };
      await vm.refreshPrices();
      await pumpEventQueue();
      final after = vm.valueSeries(ChartRange.month1, DisplayUnit.tryLira, real: false);
      final y = after.points.firstWhere((p) => p.day == yesterday);
      final yBefore = before.points.firstWhere((p) => p.day == yesterday);
      expect(y.value, greaterThan(yBefore.value));
    });

    test('a failed history read is tried again on the next holdings event', () async {
      final repo = FakePriceRepository(samplePrices())..historyError = StateError('disk');
      final portfolio = InMemoryPortfolioRepository(
        holdings: sampleHoldings,
        transactions: sampleTransactions,
      );
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: portfolio,
        prices: repo,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: FakeConnectivity(),
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();
      final yesterday = dayOnly(DateTime.now()).subtract(const Duration(days: 1));
      final before = vm.valueSeries(ChartRange.month1, DisplayUnit.tryLira, real: false);

      repo
        ..historyError = null
        ..histories = {
          'USD': {isoDay(yesterday): SamplePriceRepository.prices['USD']! * 2},
        };
      final deposit = sampleHoldings.whereType<DepositHolding>().first;
      await portfolio.updateDeposit('local', deposit); // same ids as before
      await pumpEventQueue();
      final after = vm.valueSeries(ChartRange.month1, DisplayUnit.tryLira, real: false);
      final y = after.points.firstWhere((p) => p.day == yesterday);
      final yBefore = before.points.firstWhere((p) => p.day == yesterday);
      expect(y.value, greaterThan(yBefore.value));
    });
  });
}
