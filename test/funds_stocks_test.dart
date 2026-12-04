// Funds and stocks as instruments (spec §3, data model "Instrument ids").
import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/asset_type.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('ids', () {
    test('codes are stored upper case, letters and digits only', () {
      expect(normaliseCode(' klu '), 'KLU');
      expect(normaliseCode('tı2'), 'TI2');
      expect(normaliseCode('asels.is'), 'ASELSIS');
      expect(normaliseCode(' - '), isNull);
      expect(fundId('KLU'), 'fund:KLU');
      expect(stockId('ASELS'), 'stock:ASELS');
    });

    test('a fund is built from its id: units to 4, prices to 6 decimals', () {
      final i = instrumentById('fund:ZZZ', title: 'Örnek Fon');
      expect(i.type, AssetType.fund);
      expect(i.name, 'ZZZ');
      expect(i.title, 'Örnek Fon');
      expect(i.unit, 'pay');
      expect(i.maxDecimals, 4);
      expect(i.priceDecimals, 6);
      expect(i.source, PriceSource.tefas);
      expect(i.sourceKey, 'ZZZ');
      expect(i.isListed, isTrue);
    });

    test('a stock is whole shares; popular ones bring their name', () {
      final i = instrumentById('stock:ASELS');
      expect(i.type, AssetType.stock);
      expect(i.title, 'Aselsan');
      expect(i.unit, 'adet');
      expect(i.wholeUnits, isTrue);
      expect(i.maxDecimals, 0);
      expect(i.priceDecimals, 2);
      expect(i.source, PriceSource.isyatirim);
    });

    test('the fixed catalogue is unchanged and not listed', () {
      expect(instrumentById('gram').isListed, isFalse);
      expect(() => instrumentById('nope'), throwsArgumentError);
    });

    test('a holding keeps the fund title through a save and load', () {
      const h = MarketHolding(id: 'h9', instrumentId: 'fund:ZZZ', title: 'Örnek Fon');
      final back = Holding.fromMap('h9', h.toMap()) as MarketHolding;
      expect(back.title, 'Örnek Fon');
      expect(back.instrument.title, 'Örnek Fon');
      expect(
        const MarketHolding(id: 'h1', instrumentId: 'gram').toMap().containsKey('title'),
        isFalse,
      );
    });

    test('the in-memory repository stores the title', () async {
      final repo = InMemoryPortfolioRepository(holdings: const [], transactions: const []);
      final id = await repo.addMarketHolding('local', 'fund:ZZZ', title: 'Örnek Fon');
      final holdings = await repo.watchHoldings('local').first;
      final h = holdings.single as MarketHolding;
      expect(h.id, id);
      expect(h.title, 'Örnek Fon');
    });
  });

  group('prices', () {
    test('fund prices keep 6 decimals, others 2', () {
      expect(f.price(5.139677, decimals: 6), '5,139677${f.nbsp}₺');
      expect(f.price(41.2, decimals: 6), '41,20${f.nbsp}₺');
      expect(f.price(10480), f.tl(10480));
      expect(f.priceInput(5.139677, decimals: 6), '5,139677');
      expect(f.parseNumber('5,139677'), 5.139677);
    });

    test('S5 prefills a fund price with all 6 decimals', () {
      final vm = TransactionFormViewModel(
        uid: 'local',
        args: const TransactionFormArgs(instrumentId: 'fund:KLU'),
        repository: InMemoryPortfolioRepository(holdings: const [], transactions: const []),
        existing: const [],
        marketPriceOn: (_, _) => 5.139677,
      );
      expect(vm.priceText, '5,139677');
      expect(vm.price, 5.139677);
      expect(vm.quantityLabel, 'Miktar (pay)');
    });

    test('a fund picked on S4 is priced, and a refresh that misses it keeps it', () async {
      final repo = FakePriceRepository(samplePrices())..listedPrices = {'fund:KLU': 5.139677};
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: InMemoryPortfolioRepository(
          holdings: sampleHoldings,
          transactions: sampleTransactions,
        ),
        prices: repo,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: FakeConnectivity(),
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();

      vm.watchPrice('fund:KLU');
      await pumpEventQueue();
      expect(vm.priceSnapshot['fund:KLU'], 5.139677);

      // The next refresh is asked for it but comes back without it.
      await vm.refreshPrices();
      expect(repo.lastListed, contains('fund:KLU'));
      expect(vm.priceSnapshot['fund:KLU'], 5.139677);
    });

    test('prefetching prices the funds an S4 list shows, without watching them', () async {
      final repo = FakePriceRepository(
        PriceSnapshot(prices: const {'gram': 6410}, asOf: DateTime.now()),
      )..listedPrices = {'fund:AFT': 2.18, 'fund:KLU': 5.28};
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: InMemoryPortfolioRepository(holdings: const [], transactions: const []),
        prices: repo,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: FakeConnectivity(),
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();
      await vm.prefetchPrices(['fund:AFT', 'fund:KLU']);
      expect(vm.priceSnapshot['fund:AFT'], 2.18);
      expect(vm.priceSnapshot.priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
      await vm.refreshPrices();
      expect(repo.lastListed, isEmpty);
    });

    test('held funds and stocks are passed to every refresh', () async {
      final repo = FakePriceRepository(samplePrices());
      final vm = PortfolioViewModel(
        uid: 'local',
        portfolio: InMemoryPortfolioRepository(
          holdings: [
            ...sampleHoldings,
            const MarketHolding(id: 'h9', instrumentId: 'stock:ASELS'),
          ],
          transactions: sampleTransactions,
        ),
        prices: repo,
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: FakeConnectivity(),
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();
      await vm.refreshPrices();
      expect(repo.lastListed, {'stock:ASELS'});
    });

    test('a snapshot with an added price no longer marks it failed', () {
      final s = PriceSnapshot(
        prices: const {'gram': 1},
        asOf: DateTime(2026),
        failed: const {'fund:KLU'},
        lastKnownAt: {'fund:KLU': DateTime(2025)},
      ).withPrices({'fund:KLU': ListedPrice(5.1, DateTime.utc(2026, 11, 20))});
      expect(s['fund:KLU'], 5.1);
      expect(s.failed, isEmpty);
      expect(s.lastKnownAt, isEmpty);
      expect(s.priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
      expect(s['gram'], 1);
    });
  });

  test('fund and stock colours stand out on cards in both themes', () {
    for (final c in [BirikimColors.light, BirikimColors.dark]) {
      for (final type in [AssetTypeColors.fund, AssetTypeColors.stock]) {
        expect(_contrast(type, c.surface), greaterThanOrEqualTo(3));
        expect(_contrast(type, c.bg), greaterThanOrEqualTo(3));
      }
    }
  });
}
