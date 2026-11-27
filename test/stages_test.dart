// The stage-1 setup (in-memory portfolio + sample prices + bundled TÜFE)
// must reproduce the design's numbers, so the UI can be built against it.
// PRICES=sample keeps it available now that live prices are the default.
import 'package:birikim/core/app_config.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/inflation_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sample data + sample prices total 633.669,38 ₺', () async {
    final prices = await SamplePriceRepository().loadCached();
    final today = DateTime.utc(2026, 10, 21);
    final results = {
      for (final h in sampleHoldings)
        h: PortfolioCalculator.evaluate(
          h,
          sampleTransactions.where((t) => t.holdingId == h.id),
          (id) => prices[id],
          today,
        ),
    };
    final tufe = await AssetInflationRepository().watch().first;
    final s = PortfolioCalculator.summarize(results, tufe);
    expect(s.totalValue, closeTo(633669.38, 0.005));
    expect(s.realGain, isNotNull); // real TCMB series covers 2024+
    expect(samplePricesComplete, isTrue);
  });

  test('live prices are the default', () {
    expect(AppConfig.prices, PriceMode.live);
  });

  test('bundled TÜFE is the official series', () async {
    final t = await AssetInflationRepository().watch().first;
    expect(t.firstMonth, '2020-01');
    expect(t.months['2003-01'], isNull);
    expect(t.deflator(DateTime.utc(2019, 12, 1)), isNull);
  });

  test('in-memory repository streams changes', () async {
    final repo = InMemoryPortfolioRepository();
    final first = repo.watchTransactions('local').first;
    final added = repo.watchTransactions('local').firstWhere((l) => l.isNotEmpty);
    final id = await repo.addMarketHolding('local', 'gram');
    await repo.addTransaction(
      'local',
      PortfolioTransaction(
        id: '',
        holdingId: id,
        date: DateTime.utc(2026, 1, 1),
        side: TxSide.buy,
        quantity: 1,
        price: 1,
      ),
    );
    expect(await first, isEmpty);
    expect((await added).single.holdingId, id);
  });
}
