// Value-over-time series of the S2 chart (US-2.6, spec §8.3 and §8.5).
import 'package:birikim/domain/models/chart_range.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:birikim/domain/services/value_series.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime.utc(2026, 10, 21);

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

PriceHistory hist(String id, Map<String, double> byDay) => PriceHistory(id, byDay);

ValueSeries series({
  List<Holding> holdings = const [],
  List<PortfolioTransaction> txs = const [],
  Map<String, PriceHistory> histories = const {},
  Map<String, double> todayPrices = const {},
  TufeSeries? tufe,
  DisplayUnit unit = DisplayUnit.tryLira,
  ChartRange range = ChartRange.all,
  bool real = false,
  int maxPoints = ValueSeriesCalculator.maxPoints,
}) => ValueSeriesCalculator.compute(
  holdings: holdings,
  transactions: txs,
  histories: histories,
  todayPrices: todayPrices,
  tufe: tufe ?? TufeSeries.empty,
  unit: unit,
  range: range,
  real: real,
  today: today,
  maxPoints: maxPoints,
);

ValuePoint on(ValueSeries s, String day) => s.points.firstWhere((p) => p.day == parseDay(day));

void main() {
  const buy = TxSide.buy, sell = TxSide.sell;
  const usdH = MarketHolding(id: 'u', instrumentId: 'USD');

  test('no holdings or no transactions: empty, nothing to draw', () {
    expect(series().points, isEmpty);
    expect(series(holdings: const [usdH], todayPrices: const {'USD': 46}).canDraw, isFalse);
  });

  test('daily value from history, net invested from the cash flows', () {
    final s = series(
      holdings: const [usdH],
      txs: [
        tx('u', '2026-10-17', buy, 100, 40, fee: 10),
        tx('u', '2026-10-19', sell, 40, 42, fee: 2),
      ],
      histories: {
        'USD': hist('USD', {
          '2026-10-17': 40.5,
          '2026-10-18': 41,
          '2026-10-19': 42,
          '2026-10-20': 43,
        }),
      },
      todayPrices: const {'USD': 44},
    );
    expect(s.points.map((p) => isoDay(p.day)), [
      '2026-10-17',
      '2026-10-18',
      '2026-10-19',
      '2026-10-20',
      '2026-10-21',
    ]);
    expect(on(s, '2026-10-17').value, closeTo(4050, 1e-9));
    expect(on(s, '2026-10-17').netInvested, closeTo(4010, 1e-9));
    expect(on(s, '2026-10-18').value, closeTo(4100, 1e-9));
    // After the sell: 60 left, 40 × 42 − 2 taken out.
    expect(on(s, '2026-10-19').value, closeTo(2520, 1e-9));
    expect(on(s, '2026-10-19').netInvested, closeTo(4010 - 1678, 1e-9));
    // Today uses the live price.
    expect(s.points.last.value, closeTo(60 * 44, 1e-9));
  });

  test('weekends and gaps carry the last stored price forward', () {
    final s = series(
      holdings: const [MarketHolding(id: 'f', instrumentId: 'fund:KLU')],
      txs: [tx('f', '2026-10-15', buy, 1000, 5)],
      histories: {
        'fund:KLU': hist('fund:KLU', {'2026-10-15': 5, '2026-10-16': 5.1, '2026-10-19': 5.3}),
      },
      todayPrices: const {'fund:KLU': 5.4},
    );
    expect(on(s, '2026-10-17').value, closeTo(5100, 1e-9));
    expect(on(s, '2026-10-18').value, closeTo(5100, 1e-9));
    expect(on(s, '2026-10-20').value, closeTo(5300, 1e-9));
  });

  test('without history the trade prices stand in until today', () {
    // Sample prices and silver have no history.
    final s = series(
      holdings: const [MarketHolding(id: 's', instrumentId: 'gumus')],
      txs: [tx('s', '2026-10-10', buy, 10, 70), tx('s', '2026-10-15', buy, 10, 75)],
      todayPrices: const {'gumus': 78.4},
    );
    expect(on(s, '2026-10-12').value, closeTo(700, 1e-9));
    expect(on(s, '2026-10-15').value, closeTo(1500, 1e-9));
    expect(on(s, '2026-10-20').value, closeTo(1500, 1e-9));
    expect(s.points.last.value, closeTo(1568, 1e-9));
  });

  test('trade prices fill only the days before the history starts', () {
    final s = series(
      holdings: const [MarketHolding(id: 'b', instrumentId: 'BTC')],
      txs: [tx('b', '2026-10-10', buy, 1, 100)],
      histories: {
        'BTC': hist('BTC', {'2026-10-15': 200}),
      },
      todayPrices: const {'BTC': 300},
    );
    expect(on(s, '2026-10-14').value, 100);
    expect(on(s, '2026-10-15').value, 200);
    expect(on(s, '2026-10-20').value, 200);
  });

  test('deposits accrue daily; TL cash counts at face value', () {
    final dep = DepositHolding(
      id: 'd',
      bank: 'Akbank',
      principal: 36500,
      ratePct: 10,
      startDate: parseDay('2026-10-11'),
      termDays: 5,
    );
    final s = series(
      holdings: [
        dep,
        const MarketHolding(id: 'c', instrumentId: 'TRY'),
      ],
      txs: [tx('c', '2026-10-13', buy, 1000, 1)],
    );
    expect(s.points.first.day, parseDay('2026-10-11'));
    expect(on(s, '2026-10-11').value, closeTo(36500, 1e-9));
    expect(on(s, '2026-10-12').value, closeTo(36510, 1e-9));
    expect(on(s, '2026-10-13').value, closeTo(36520 + 1000, 1e-9));
    expect(on(s, '2026-10-13').netInvested, 37500);
    // Matured after 5 days: stops accruing.
    expect(on(s, '2026-10-20').value, closeTo(36550 + 1000, 1e-9));
  });

  test('a holding with no price today is left out, as in the dashboard total', () {
    final s = series(
      holdings: const [
        usdH,
        MarketHolding(id: 'f', instrumentId: 'fund:XYZ'),
      ],
      txs: [tx('u', '2026-10-20', buy, 10, 40), tx('f', '2026-10-20', buy, 10, 7)],
      todayPrices: const {'USD': 41},
    );
    expect(s.points.last.value, 410);
    expect(s.points.last.netInvested, 400);
  });

  test('the last point equals the summary total and net invested', () {
    const ceyrek = MarketHolding(id: 'c', instrumentId: 'ceyrek');
    final txs = [
      tx('c', '2025-03-12', buy, 4, 5650),
      tx('c', '2026-05-02', sell, 1, 9080, fee: 20),
      tx('u', '2024-06-01', buy, 300, 32.3),
    ];
    const prices = {'ceyrek': 10480.0, 'USD': 46.85};
    final s = series(holdings: const [ceyrek, usdH], txs: txs, todayPrices: prices);
    final sum = PortfolioCalculator.summarize({
      for (final h in const [ceyrek, usdH])
        h: PortfolioCalculator.evaluate(
          h,
          txs.where((t) => t.holdingId == h.id),
          (id) => prices[id],
          today,
        ),
    }, TufeSeries.empty);
    expect(s.points.last.value, closeTo(sum.totalValue, 1e-6));
    expect(s.points.last.netInvested, closeTo(sum.netInvested, 1e-6));
  });

  group('unit', () {
    final txs = [tx('u', '2026-10-19', buy, 100, 40)];
    final h = {
      'USD': hist('USD', {'2026-10-19': 40, '2026-10-20': 50}),
    };

    test('nominal: each day at that day\'s rate', () {
      final s = series(
        holdings: const [usdH],
        txs: txs,
        histories: h,
        todayPrices: const {'USD': 50},
        unit: DisplayUnit.usd,
      );
      // 100 dollars are 100 dollars every day; net 4.000 ₺ shrinks in $.
      expect(on(s, '2026-10-19').value, closeTo(100, 1e-9));
      expect(on(s, '2026-10-20').value, closeTo(100, 1e-9));
      expect(on(s, '2026-10-19').netInvested, closeTo(100, 1e-9));
      expect(on(s, '2026-10-20').netInvested, closeTo(80, 1e-9));
    });

    test('gram gold uses the gram price; before its history, the earliest one', () {
      final s = series(
        holdings: const [usdH],
        txs: [tx('u', '2026-10-17', buy, 100, 40)],
        histories: {
          'gram': hist('gram', {'2026-10-19': 4000}),
        },
        todayPrices: const {'USD': 40, 'gram': 5000},
        unit: DisplayUnit.gramGold,
      );
      expect(on(s, '2026-10-17').value, closeTo(1, 1e-9));
      expect(on(s, '2026-10-20').value, closeTo(1, 1e-9));
      expect(s.points.last.value, closeTo(0.8, 1e-9));
    });

    test('real: restated values are converted at today\'s rate', () {
      final tufe = TufeSeries({'2026-09': 100, '2026-10': 110});
      final s = series(
        holdings: const [usdH],
        txs: [tx('u', '2026-09-30', buy, 100, 40)],
        histories: {
          'USD': hist('USD', {'2026-09-30': 40, '2026-10-01': 44}),
        },
        todayPrices: const {'USD': 44},
        unit: DisplayUnit.usd,
        tufe: tufe,
        real: true,
      );
      expect(s.realUnavailable, isFalse);
      final first = on(s, '2026-09-30');
      // 4.000 ₺ in Sep money × 1,1 = 4.400 ₺ today = 100 $ at today's 44.
      expect(first.value, closeTo(100, 1e-9));
      expect(first.netInvested, closeTo(100, 1e-9));
      expect(s.points.last.value, closeTo(100, 1e-9));
    });
  });

  group('real', () {
    final tufe = TufeSeries({'2026-08': 100, '2026-09': 105, '2026-10': 110});

    test('both lines are restated into the latest month\'s money', () {
      final s = series(
        holdings: const [MarketHolding(id: 'c', instrumentId: 'TRY')],
        txs: [tx('c', '2026-08-10', buy, 1000, 1), tx('c', '2026-09-10', buy, 1000, 1)],
        tufe: tufe,
        real: true,
      );
      expect(on(s, '2026-08-10').value, closeTo(1100, 1e-9));
      expect(on(s, '2026-08-10').netInvested, closeTo(1100, 1e-9));
      expect(on(s, '2026-09-10').value, closeTo(2000 * 110 / 105, 1e-9));
      expect(on(s, '2026-09-10').netInvested, closeTo(1100 + 1000 * 110 / 105, 1e-9));
      // Today (after the latest month): factor 1, the cash lost to inflation.
      expect(s.points.last.value, closeTo(2000, 1e-9));
    });

    test('a flow before the series: nominal, flagged unavailable', () {
      final s = series(
        holdings: const [MarketHolding(id: 'c', instrumentId: 'TRY')],
        txs: [tx('c', '2026-07-10', buy, 1000, 1)],
        tufe: tufe,
        real: true,
      );
      expect(s.realUnavailable, isTrue);
      expect(s.points.first.value, 1000);
      expect(s.points.first.netInvested, 1000);
    });

    test('nominal view is never flagged', () {
      final s = series(
        holdings: const [MarketHolding(id: 'c', instrumentId: 'TRY')],
        txs: [tx('c', '2026-07-10', buy, 1000, 1)],
        tufe: tufe,
      );
      expect(s.realUnavailable, isFalse);
    });
  });

  group('range', () {
    final txs = [tx('c', '2024-01-05', buy, 1000, 1), tx('c', '2026-10-01', buy, 500, 1)];
    const cash = [MarketHolding(id: 'c', instrumentId: 'TRY')];

    test('starts the range\'s days back, counting earlier flows in net invested', () {
      final s = series(holdings: cash, txs: txs, range: ChartRange.month1);
      expect(s.startDay, parseDay('2026-09-21'));
      expect(s.points.first.netInvested, 1000);
      expect(s.points.last.netInvested, 1500);
      expect(s.points, hasLength(31));
    });

    test('starts at the first flow when that is later', () {
      final s = series(holdings: cash, txs: [txs.last], range: ChartRange.year1);
      expect(s.startDay, parseDay('2026-10-01'));
    });

    test('Tümü starts at the first flow and is sampled down', () {
      final s = series(holdings: cash, txs: txs, range: ChartRange.all, maxPoints: 50);
      expect(s.startDay, parseDay('2024-01-05'));
      expect(s.points, hasLength(50));
      expect(s.points.last.day, today);
    });

    test('codes map to ranges, unknown ones to 1Y', () {
      expect(ChartRange.fromCode('3A'), ChartRange.month3);
      expect(ChartRange.fromCode('Tümü'), ChartRange.all);
      expect(ChartRange.fromCode(null), ChartRange.year1);
    });
  });
}
