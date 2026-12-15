// S3 price history with trade markers (US-3.2).
import 'package:birikim/domain/models/chart_range.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/domain/services/price_series.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime.utc(2026, 10, 21);

PortfolioTransaction tx(String date, TxSide side, double price) => PortfolioTransaction(
  id: date + side.name,
  holdingId: 'h',
  date: parseDay(date),
  side: side,
  quantity: 1,
  price: price,
);

PriceSeries series(
  Map<String, double> history, {
  double? todayPrice = 110,
  List<PortfolioTransaction> trades = const [],
  ChartRange range = ChartRange.year1,
  int maxPoints = PriceSeriesCalculator.maxPoints,
}) => PriceSeriesCalculator.compute(
  history: PriceHistory('USD', history),
  todayPrice: todayPrice,
  trades: trades,
  range: range,
  today: today,
  maxPoints: maxPoints,
);

void main() {
  test('stored days in the range, then today\'s price', () {
    final s = series({'2025-10-20': 90, '2025-10-21': 95, '2026-10-20': 105});
    expect(s.points.map((p) => isoDay(p.day)), ['2025-10-21', '2026-10-20', '2026-10-21']);
    expect(s.points.map((p) => p.price), [95, 105, 110]);
    expect(s.canDraw, isTrue);
  });

  test('a stored row for today gives way to the live price', () {
    final s = series({'2026-10-20': 100, '2026-10-21': 108});
    expect(s.points.last.price, 110);
    expect(s.points, hasLength(2));
  });

  test('without history only today is known: nothing to draw', () {
    expect(series({}).canDraw, isFalse);
    expect(series({}, todayPrice: null).points, isEmpty);
  });

  test('trades in the window become markers at their date and price', () {
    final s = series(
      {'2026-09-01': 100, '2026-10-01': 104},
      trades: [
        tx('2026-10-05', TxSide.sell, 107),
        tx('2026-09-10', TxSide.buy, 99),
        tx('2026-08-01', TxSide.buy, 90),
      ],
    );
    expect(s.markers.map((m) => (isoDay(m.day), m.price, m.side)), [
      ('2026-09-10', 99.0, TxSide.buy),
      ('2026-10-05', 107.0, TxSide.sell),
    ]);
  });

  test('Tümü opens 20 days before the first trade', () {
    const h = {'2026-01-01': 80.0, '2026-02-01': 85.0, '2026-03-01': 90.0};
    // 15.02 − 20 days = 26.01: 01.01 is left out.
    final s = series(h, trades: [tx('2026-02-15', TxSide.buy, 86)], range: ChartRange.all);
    expect(s.startDay, parseDay('2026-02-01'));
    expect(s.markers, hasLength(1));
    // 15.03 − 20 days = 23.02.
    final later = series(h, trades: [tx('2026-03-15', TxSide.buy, 91)], range: ChartRange.all);
    expect(later.startDay, parseDay('2026-03-01'));
  });

  test('long histories are sampled down, keeping both ends', () {
    final h = <String, double>{};
    for (var d = 0; d < 300; d++) {
      h[isoDay(today.subtract(Duration(days: 300 - d)))] = 100.0 + d;
    }
    final s = series(h, maxPoints: 40);
    expect(s.points, hasLength(40));
    expect(s.points.first.day, today.subtract(const Duration(days: 300)));
    expect(s.points.last.day, today);
  });
}
