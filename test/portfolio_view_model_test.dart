// PortfolioViewModel's price refresh outside any widget (US-2.5).
import 'dart:async';

import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

PortfolioViewModel newViewModel(FakePriceRepository prices) => PortfolioViewModel(
  uid: 'local',
  portfolio: InMemoryPortfolioRepository(
    holdings: sampleHoldings,
    transactions: sampleTransactions,
  ),
  prices: prices,
  inflation: FakeInflationRepository(syntheticTufe()),
  connectivity: FakeConnectivity(),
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
}
