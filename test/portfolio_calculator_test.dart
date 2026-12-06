// Cross-checks the calculator against the design prototype's sample portfolio
// (docs/design/design-handoff.md, "Sample data in the prototype"):
// total 633.669,38 ₺, nominal +148.659,38 ₺ (+30,7 %), real −5.442,58 ₺ (−0,9 %).
import 'package:birikim/domain/models/asset_type.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/prototype_tufe.dart';

final today = DateTime.utc(2026, 10, 21);

const prices = {'ceyrek': 10480.0, 'gram': 6410.0, 'USD': 46.85, 'BTC': 5150000.0, 'TRY': 1.0};

var _n = 0;
PortfolioTransaction tx(
  String holding,
  String date,
  TxSide side,
  double qty,
  double price, {
  double fee = 0,
}) => PortfolioTransaction(
  id: 't${_n++}',
  holdingId: holding,
  date: parseDay(date),
  side: side,
  quantity: qty,
  price: price,
  fee: fee,
  createdAt: DateTime.fromMillisecondsSinceEpoch(_n),
);

void main() {
  const buy = TxSide.buy, sell = TxSide.sell;
  final holdings = <Holding, List<PortfolioTransaction>>{
    const MarketHolding(id: 'h1', instrumentId: 'ceyrek'): [
      tx('h1', '2025-03-12', buy, 4, 5650),
      tx('h1', '2025-11-02', buy, 2, 9080),
    ],
    const MarketHolding(id: 'h2', instrumentId: 'gram'): [
      tx('h2', '2024-09-15', buy, 10, 2950),
      tx('h2', '2026-02-10', buy, 5, 5900),
    ],
    const MarketHolding(id: 'h3', instrumentId: 'USD'): [
      tx('h3', '2024-06-01', buy, 3000, 32.3),
      tx('h3', '2025-08-20', buy, 2000, 40.9),
      tx('h3', '2026-05-14', sell, 500, 45.2),
    ],
    const MarketHolding(id: 'h4', instrumentId: 'BTC'): [
      tx('h4', '2025-01-20', buy, 0.015, 3600000, fee: 150),
    ],
    DepositHolding(
      id: 'h5',
      bank: 'Akbank',
      principal: 150000,
      ratePct: 42,
      startDate: parseDay('2026-08-15'),
      termDays: 92,
    ): const [],
    const MarketHolding(id: 'h6', instrumentId: 'TRY'): [tx('h6', '2026-07-01', buy, 25000, 1)],
  };

  Map<Holding, HoldingResult> evaluateAll() => {
    for (final e in holdings.entries)
      e.key: PortfolioCalculator.evaluate(e.key, e.value, (id) => prices[id], today),
  };

  test('per-holding values match the prototype', () {
    final r = evaluateAll().map((h, v) => MapEntry(h.id, v));
    expect(r['h1']!.value, closeTo(62880, 0.005));
    expect(r['h1']!.averageCost, closeTo(6793.33, 0.005));
    expect(r['h2']!.value, closeTo(96150, 0.005));
    expect(r['h3']!.quantity, 4500);
    expect(r['h3']!.value, closeTo(210825, 0.005));
    expect(r['h4']!.averageCost, closeTo(3610000, 0.005));
    expect(r['h5']!.value, closeTo(161564.38, 0.005));
    expect(r['h5']!.deposit!.daysLeft, 25);
    expect(r['h6']!.value, 25000);
  });

  test('per-holding real gain matches the S3 designs', () {
    final r = evaluateAll().map((h, v) => MapEntry(h.id, v));
    final tufe = prototypeTufe();
    // 05-S3-detail-ceyrek.png and 06-S3-detail-usd.png, "Reel getiri".
    expect(PortfolioCalculator.realGain(r['h1']!, tufe), closeTo(10330.86, 0.01));
    expect(PortfolioCalculator.realGain(r['h3']!, tufe), closeTo(-38521.39, 0.01));
    // Unrealised gain and its % on the same screens.
    expect(r['h1']!.unrealised, closeTo(22120, 0.005));
    expect(r['h1']!.unrealisedPct, closeTo(0.543, 0.0005));
    expect(r['h3']!.realised, closeTo(4730, 0.005));
    // 07-S3-detail-deposit.png: accrued +11.564,38 (+7,7 %), real +9.539,28.
    expect(r['h5']!.deposit!.accrued, closeTo(11564.38, 0.005));
    expect(r['h5']!.unrealisedPct, closeTo(0.077, 0.0005));
    expect(r['h5']!.deposit!.valueAtMaturity, closeTo(165879.45, 0.005));
    expect(PortfolioCalculator.realGain(r['h5']!, tufe), closeTo(9539.28, 0.01));
  });

  test('portfolio totals match the prototype', () {
    final s = PortfolioCalculator.summarize(evaluateAll(), prototypeTufe());
    expect(s.totalValue, closeTo(633669.38, 0.005));
    expect(s.netInvested, closeTo(485010, 0.005));
    expect(s.nominalGain, closeTo(148659.38, 0.005));
    expect(s.nominalPct, closeTo(0.3065, 0.0005));
    expect(s.realGain, closeTo(-5442.58, 0.01));
    expect(s.realPct, closeTo(-0.0085, 0.0005));
    expect(s.missingPrices, isEmpty);
  });

  test('sell realises gain against average cost', () {
    final usd = holdings.entries.firstWhere((e) => e.key.id == 'h3').value;
    final r = PortfolioCalculator.evaluateMarket(usd, price: 46.85);
    // avg after two buys = (96900 + 81800) / 5000 = 35.74
    expect(r.averageCost, closeTo(35.74, 1e-9));
    expect(r.realised, closeTo(500 * (45.2 - 35.74), 1e-6));
  });

  test('a sale at exactly the average cost still counts as sold', () {
    final r = PortfolioCalculator.evaluateMarket([
      tx('h1', '2025-03-12', buy, 4, 5000),
      tx('h1', '2025-06-01', sell, 1, 5000),
    ], price: 6000);
    expect(r.realised, 0);
    expect(r.sold, isTrue);
    final unsold = PortfolioCalculator.evaluateMarket([
      tx('h1', '2025-03-12', buy, 4, 5000),
    ], price: 6000);
    expect(unsold.sold, isFalse);
  });

  test('a sale at the shown average of awkward buys is sold, near zero', () {
    final r = PortfolioCalculator.evaluateMarket([
      tx('h1', '2025-03-12', buy, 1, 0.1),
      tx('h1', '2025-04-12', buy, 2, 0.2),
      tx('h1', '2025-06-01', sell, 1, 0.1666666667),
    ], price: 1);
    expect(r.sold, isTrue);
    expect(r.realised, closeTo(0, 1e-9));
  });

  test('real return unavailable when a flow predates TÜFE coverage', () {
    final late = TufeSeries({'2025-01': 100, '2025-02': 102});
    final s = PortfolioCalculator.summarize(evaluateAll(), late);
    expect(s.realNetInvested, isNull);
    expect(s.realGain, isNull);
  });

  test('missing price excludes the holding and is reported', () {
    final r = {
      for (final e in holdings.entries)
        e.key: PortfolioCalculator.evaluate(
          e.key,
          e.value,
          (id) => id == 'BTC' ? null : prices[id],
          today,
        ),
    };
    final s = PortfolioCalculator.summarize(r, prototypeTufe());
    expect(s.missingPrices, {'h4'});
    expect(s.totalValue, closeTo(633669.38 - 77250, 0.005));

    // The unpriced holding's cost is left out too, so it can't read as a loss.
    final all = PortfolioCalculator.summarize(evaluateAll(), prototypeTufe());
    final btc = r.entries.firstWhere((e) => e.key.id == 'h4').value;
    expect(s.netInvested, closeTo(all.netInvested - btc.netInvested, 0.005));
    expect(s.nominalGain, closeTo(all.nominalGain - (77250 - btc.netInvested), 0.005));
    expect(s.realNetInvested, isNotNull);
  });

  test('oversell detection', () {
    final txs = [tx('x', '2026-01-01', buy, 10, 1), tx('x', '2026-02-01', sell, 10, 1)];
    expect(PortfolioCalculator.quantityNeverNegative(txs), isTrue);
    expect(
      PortfolioCalculator.quantityNeverNegative([...txs, tx('x', '2026-01-15', sell, 1, 1)]),
      isFalse,
    );
    expect(PortfolioCalculator.quantityOn(txs, parseDay('2026-01-20')), 10);
  });

  test('trade total adds the fee to a buy and deducts it from a sell', () {
    // S5 buy design: 2 çeyrek × 10.480 = 20.960,00, no fee.
    final b = PortfolioCalculator.tradeTotal(buy, quantity: 2, price: 10480);
    expect(b.amount, 20960);
    expect(b.total, 20960);
    final withFee = PortfolioCalculator.tradeTotal(buy, quantity: 2, price: 10480, fee: 40);
    expect(withFee.total, 21000);
    final s = PortfolioCalculator.tradeTotal(sell, quantity: 500, price: 46.85, fee: 25);
    expect(s.amount, closeTo(23425, 1e-9));
    expect(s.total, closeTo(23400, 1e-9));
  });

  test('sell preview realises against the average cost held on the date', () {
    final usd = holdings.entries.firstWhere((e) => e.key.id == 'h3').value;
    // S5 sell design: 500 USD at 46,85 with 4.500 held at an average of 35,74.
    expect(PortfolioCalculator.quantityOn(usd, today), closeTo(4500, 1e-9));
    expect(
      PortfolioCalculator.realisedOnSell(usd, date: today, quantity: 500, price: 46.85),
      closeTo(5555, 1e-6),
    );
    expect(
      PortfolioCalculator.realisedOnSell(usd, date: today, quantity: 500, price: 30, fee: 20),
      closeTo(500 * (30 - 35.74) - 20, 1e-6),
    );
    // More than is held, or nothing held yet on that day.
    expect(
      PortfolioCalculator.realisedOnSell(usd, date: today, quantity: 6000, price: 46.85),
      isNull,
    );
    expect(
      PortfolioCalculator.realisedOnSell(
        usd,
        date: parseDay('2024-01-01'),
        quantity: 1,
        price: 46.85,
      ),
      isNull,
    );
  });

  test('gain card: inflation erosion and comparison bar', () {
    final s = PortfolioCalculator.summarize(evaluateAll(), prototypeTufe());
    // Real is a loss: inflation ate the whole nominal gain and then some.
    expect(s.inflationErosion, closeTo(148659.38 + 5442.58, 0.01));
    expect(s.gainBar.nominal, 1);
    expect(s.gainBar.real, 0);

    // Design F1: nominal +85,5 %, real +33,7 % → real fills ~39 % of the bar.
    const f1 = PortfolioSummary(
      totalValue: 41920,
      netInvested: 22600,
      realNetInvested: 31344.93,
      allocation: {},
      missingPrices: {},
    );
    expect(f1.inflationErosion, closeTo(19320 - 10575.07, 0.005));
    expect(f1.gainBar.nominal, 1);
    expect(f1.gainBar.real, closeTo(f1.realPct! / f1.nominalPct!, 1e-9));

    // Unavailable real return: no erosion, bar scaled to nominal alone.
    final na = PortfolioCalculator.summarize(evaluateAll(), TufeSeries({'2025-01': 100}));
    expect(na.inflationErosion, isNull);
    expect(na.gainBar, (nominal: 1.0, real: 0.0));

    // Tiny returns don't fill the bar.
    const flat = PortfolioSummary(
      totalValue: 1001,
      netInvested: 1000,
      realNetInvested: 1000,
      allocation: {},
      missingPrices: {},
    );
    expect(flat.gainBar.nominal, closeTo(0.1, 1e-9));
  });

  test('allocation slices match the prototype, in asset type order', () {
    final s = PortfolioCalculator.summarize(evaluateAll(), prototypeTufe());
    final slices = s.allocationSlices;
    // No funds or stocks in the prototype portfolio.
    expect(slices.map((a) => a.type), [
      AssetType.gold,
      AssetType.fx,
      AssetType.crypto,
      AssetType.deposit,
      AssetType.cash,
    ]);
    expect(slices.map((a) => a.value).toList(), [
      closeTo(159030, 0.005),
      closeTo(210825, 0.005),
      closeTo(77250, 0.005),
      closeTo(161564.38, 0.005),
      closeTo(25000, 0.005),
    ]);
    expect(slices.map((a) => (a.share * 1000).round() / 10), [25.1, 33.3, 12.2, 25.5, 3.9]);
    expect(slices.fold(0.0, (t, a) => t + a.share), closeTo(1, 1e-9));
  });

  test('allocation leaves out empty types', () {
    const s = PortfolioSummary(
      totalValue: 41920,
      netInvested: 22600,
      realNetInvested: null,
      allocation: {AssetType.gold: 41920, AssetType.cash: 0},
      missingPrices: {},
    );
    expect(s.allocationSlices.single.type, AssetType.gold);
    expect(s.allocationSlices.single.share, 1);
  });

  test('deposit quote matches the design form', () {
    // Screenshot 11: 150.000 ₺ at 42 % for 92 days from 21.10.2026.
    final q = PortfolioCalculator.quoteDeposit(
      principal: 150000,
      ratePct: 42,
      startDate: today,
      termDays: 92,
    );
    expect(q.maturityDate, DateTime.utc(2027, 1, 21));
    expect(q.valueAtMaturity, closeTo(165879.45, 0.005));
    expect(q.interest, closeTo(15879.45, 0.005));
  });

  test('deposit quote agrees with the evaluated deposit', () {
    final d = DepositHolding(
      id: 'd',
      bank: 'Ziraat',
      principal: 80000,
      ratePct: 38.5,
      startDate: parseDay('2026-03-01'),
      termDays: 181,
    );
    final q = PortfolioCalculator.quoteDeposit(
      principal: d.principal,
      ratePct: d.ratePct,
      startDate: d.startDate,
      termDays: d.termDays,
    );
    final r = PortfolioCalculator.evaluateDeposit(d, today);
    expect(q.maturityDate, d.maturityDate);
    expect(q.maturityDate, DateTime.utc(2026, 8, 29));
    expect(r.deposit!.matured, isTrue);
    expect(r.value, closeTo(q.valueAtMaturity, 1e-6));
    expect(q.interest, closeTo(80000 * 0.385 * 181 / 365, 1e-6));
  });

  test('unit conversion', () {
    expect(
      PortfolioCalculator.convert(633669.38, DisplayUnit.usd, usdTry: 46.85, gramGoldTry: 6410),
      closeTo(13525.49, 0.005),
    );
    expect(
      PortfolioCalculator.convert(
        633669.38,
        DisplayUnit.gramGold,
        usdTry: 46.85,
        gramGoldTry: 6410,
      ),
      closeTo(98.86, 0.005),
    );
  });
}
