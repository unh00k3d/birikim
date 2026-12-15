// Price history with trade markers for the S3 chart (US-3.2). Pure Dart,
// unit-tested in test/price_series_test.dart.
import '../models/chart_range.dart';
import '../models/day.dart';
import '../models/portfolio_transaction.dart';
import '../models/price_snapshot.dart';

/// A day's ₺ unit price.
typedef PricePoint = ({DateTime day, double price});

/// A buy or sell drawn on the price line, at its date and own price.
typedef TradeMarker = ({DateTime day, double price, TxSide side});

/// The S3 chart's line and markers.
class PriceSeries {
  const PriceSeries(this.points, this.markers);

  static const empty = PriceSeries([], []);

  /// Oldest first; the last point is today when today's price is known.
  final List<PricePoint> points;

  /// Trades on or after the first point, oldest first.
  final List<TradeMarker> markers;

  /// A line needs two days at least.
  bool get canDraw => points.length >= 2;

  DateTime? get startDay => points.isEmpty ? null : points.first.day;
}

class PriceSeriesCalculator {
  const PriceSeriesCalculator._();

  /// Most points a line keeps; longer ranges are sampled evenly.
  static const maxPoints = 120;

  /// Days shown before the first trade with [ChartRange.all] (prototype).
  static const leadDays = 20;

  /// The stored daily prices of [history] over [range] back from [today],
  /// plus [todayPrice], and the instrument's [trades] in that window. For
  /// [ChartRange.all] the window opens [leadDays] before the first trade.
  /// Only stored prices are drawn: without history there is no line.
  static PriceSeries compute({
    required PriceHistory? history,
    required double? todayPrice,
    required Iterable<PortfolioTransaction> trades,
    required ChartRange range,
    required DateTime today,
    int maxPoints = PriceSeriesCalculator.maxPoints,
  }) {
    final end = dayOnly(today);
    final sorted = sortedByDate(trades);
    final DateTime start;
    if (range.days case final days?) {
      start = end.subtract(Duration(days: days));
    } else if (sorted.isNotEmpty) {
      start = sorted.first.date.subtract(const Duration(days: leadDays));
    } else {
      start = DateTime.utc(0);
    }

    final byDay = <DateTime, double>{
      for (final e in (history?.byDay ?? const <String, double>{}).entries)
        if (_within(parseDay(e.key), start, end)) parseDay(e.key): e.value,
      end: ?todayPrice,
    };
    final days = byDay.keys.toList()..sort();
    final kept = days.length <= maxPoints
        ? days
        : [
            for (var k = 0; k < maxPoints; k++)
              days[(k * (days.length - 1) / (maxPoints - 1)).round()],
          ];
    final points = [for (final d in kept) (day: d, price: byDay[d]!)];
    if (points.isEmpty) return PriceSeries.empty;

    final first = points.first.day;
    return PriceSeries(points, [
      for (final t in sorted)
        if (_within(t.date, first, end)) (day: t.date, price: t.price, side: t.side),
    ]);
  }

  static bool _within(DateTime d, DateTime from, DateTime to) =>
      !d.isBefore(from) && !d.isAfter(to);
}
