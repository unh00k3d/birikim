// Value-over-time series for the S2 chart (US-2.6, spec §8.3 and §8.5).
// Pure Dart, no I/O, so it can be unit-tested (test/value_series_test.dart).
import '../models/chart_range.dart';
import '../models/day.dart';
import '../models/display_unit.dart';
import '../models/holding.dart';
import '../models/instrument.dart';
import '../models/portfolio_transaction.dart';
import '../models/price_snapshot.dart';
import '../models/tufe_series.dart';
import 'portfolio_calculator.dart';

const _eps = 1e-9;

/// One day of the value chart, in the display unit.
class ValuePoint {
  const ValuePoint(this.day, this.value, this.netInvested);

  /// UTC midnight.
  final DateTime day;

  /// Portfolio value that day.
  final double value;

  /// Money put in minus money taken out up to that day (spec §8.2).
  final double netInvested;
}

/// The S2 chart's two lines and whether the real view had to fall back.
class ValueSeries {
  const ValueSeries(this.points, {this.realUnavailable = false});

  static const empty = ValueSeries([]);

  /// Oldest first; the last point is today.
  final List<ValuePoint> points;

  /// The real view was asked for, but a cash flow predates the TÜFE series,
  /// so [points] are nominal ("Reel grafik için enflasyon verisi eksik").
  final bool realUnavailable;

  /// A line needs two days at least.
  bool get canDraw => points.length >= 2;

  DateTime? get startDay => points.isEmpty ? null : points.first.day;
}

/// Daily ₺ prices of one instrument, looked up on or before a day.
class _PriceLine {
  _PriceLine(Map<int, double> byDay) : _days = byDay.keys.toList()..sort(), _byDay = byDay;

  final List<int> _days;
  final Map<int, double> _byDay;

  bool get isEmpty => _days.isEmpty;

  /// Price of the latest day on or before [day]; null if there is none.
  double? onOrBefore(int day) {
    var lo = 0, hi = _days.length - 1, found = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_days[mid] <= day) {
        found = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return found < 0 ? null : _byDay[_days[found]];
  }

  /// Price of the earliest known day.
  double? get first => isEmpty ? null : _byDay[_days.first];
}

int _dayNo(DateTime d) => dayOnly(d).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

DateTime _dayOf(int n) =>
    DateTime.fromMillisecondsSinceEpoch(n * Duration.millisecondsPerDay, isUtc: true);

class ValueSeriesCalculator {
  const ValueSeriesCalculator._();

  /// Most points a series keeps; longer ranges are sampled evenly (the
  /// first and last day always stay).
  static const maxPoints = 120;

  /// Daily portfolio value and net invested from the start of [range] (or
  /// the first cash flow, if later) to [today], in [unit].
  ///
  /// - A day's price is the stored [histories] price on or before it
  ///   (weekends and gaps carry forward); today's is [todayPrices]. Before an
  ///   instrument's history starts, or without history (sample prices,
  ///   silver), the holding's own trade prices stand in, carried forward.
  /// - Holdings with no price today are left out entirely, value and cost,
  ///   as in [PortfolioCalculator.summarize], so the last point matches the
  ///   dashboard total.
  /// - Nominal: each day is converted at that day's USD or gram gold price
  ///   (§8.5); before the first stored rate, the earliest known one is used.
  /// - [real]: both lines are restated into the latest TÜFE month's money
  ///   (§8.3) and converted at today's rate. If any cash flow predates the
  ///   series, the result is nominal with [ValueSeries.realUnavailable].
  static ValueSeries compute({
    required List<Holding> holdings,
    required List<PortfolioTransaction> transactions,
    required Map<String, PriceHistory> histories,
    required Map<String, double> todayPrices,
    required TufeSeries tufe,
    required DisplayUnit unit,
    required ChartRange range,
    required bool real,
    required DateTime today,
    int maxPoints = ValueSeriesCalculator.maxPoints,
  }) {
    final todayNo = _dayNo(today);
    final txsOf = <String, List<PortfolioTransaction>>{};
    for (final t in transactions) {
      (txsOf[t.holdingId] ??= []).add(t);
    }

    double? priceToday(String id) => id == cashInstrumentId ? 1 : todayPrices[id];

    // Per included holding: its value on a day.
    final valuers = <double Function(int day)>[];
    final flows = <CashFlow>[];
    final lines = <String, _PriceLine>{};
    final tradeLines = <String, Map<int, double>>{};

    _PriceLine lineOf(String id) => lines[id] ??= _PriceLine({
      for (final e in (histories[id]?.byDay ?? const <String, double>{}).entries)
        if (_dayNo(parseDay(e.key)) <= todayNo) _dayNo(parseDay(e.key)): e.value,
      todayNo: ?priceToday(id),
    });

    for (final h in holdings) {
      switch (h) {
        case DepositHolding():
          if (_dayNo(h.startDate) > todayNo) continue;
          flows.add(CashFlow(h.startDate, h.principal));
          valuers.add((day) => PortfolioCalculator.evaluateDeposit(h, _dayOf(day)).value ?? 0);
        case MarketHolding():
          if (priceToday(h.instrumentId) == null) continue;
          final txs = sortedByDate(txsOf[h.id] ?? const [])
              .where((t) => _dayNo(t.date) <= todayNo)
              .toList();
          if (txs.isEmpty) continue;
          for (final t in txs) {
            flows.add(CashFlow(t.date, t.cashFlow));
            (tradeLines[h.instrumentId] ??= {})[_dayNo(t.date)] = t.price;
          }
          valuers.add(_marketValuer(h.instrumentId, txs, () => lineOf(h.instrumentId), tradeLines));
      }
    }
    if (flows.isEmpty) return ValueSeries.empty;

    flows.sort((a, b) => a.date.compareTo(b.date));
    final firstNo = _dayNo(flows.first.date);
    final startNo = range.days == null ? firstNo : _max(firstNo, todayNo - range.days!);

    // Real view only if every flow can be restated (the gain card's rule).
    final deflators = real ? [for (final f in flows) tufe.deflator(f.date)] : const <double?>[];
    final useReal = real && deflators.every((k) => k != null);

    // Display-unit rate of a day (₺ per unit).
    final rateId = switch (unit) {
      DisplayUnit.tryLira => null,
      DisplayUnit.usd => usdId,
      DisplayUnit.gramGold => gramGoldId,
    };
    final rateLine = rateId == null ? null : _withTrades(lineOf(rateId), tradeLines[rateId]);
    double? rateOn(int day) {
      if (rateLine == null) return 1;
      if (useReal) return rateLine.onOrBefore(todayNo);
      return rateLine.onOrBefore(day) ?? rateLine.first;
    }

    final total = todayNo - startNo + 1;
    final keep = _sampleDays(total, maxPoints);
    final points = <ValuePoint>[];
    var fi = 0;
    var net = 0.0;
    for (var i = 0; i < total; i++) {
      final day = startNo + i;
      while (fi < flows.length && _dayNo(flows[fi].date) <= day) {
        net += useReal ? flows[fi].amount * deflators[fi]! : flows[fi].amount;
        fi++;
      }
      if (!keep.contains(i)) continue;
      final rate = rateOn(day);
      if (rate == null || rate == 0) continue;
      var value = 0.0;
      for (final v in valuers) {
        value += v(day);
      }
      if (useReal) value *= tufe.deflator(_dayOf(day)) ?? 1;
      points.add(ValuePoint(_dayOf(day), value / rate, net / rate));
    }
    return ValueSeries(points, realUnavailable: real && !useReal);
  }

  /// Value of a market holding on a day: the quantity held after that
  /// day's trades × that day's price.
  static double Function(int) _marketValuer(
    String instrumentId,
    List<PortfolioTransaction> txs,
    _PriceLine Function() line,
    Map<String, Map<int, double>> tradeLines,
  ) {
    // Quantity after each trade day, in date order.
    final qtyDays = <int>[];
    final qtys = <double>[];
    var q = 0.0;
    for (final t in txs) {
      q += t.isBuy ? t.quantity : -t.quantity;
      final d = _dayNo(t.date);
      if (qtyDays.isNotEmpty && qtyDays.last == d) {
        qtys[qtys.length - 1] = q;
      } else {
        qtyDays.add(d);
        qtys.add(q);
      }
    }
    _PriceLine? prices;
    return (day) {
      var qty = 0.0;
      for (var i = 0; i < qtyDays.length && qtyDays[i] <= day; i++) {
        qty = qtys[i];
      }
      if (qty.abs() < _eps) return 0;
      prices ??= _withTrades(line(), tradeLines[instrumentId]);
      return qty * (prices!.onOrBefore(day) ?? 0);
    };
  }

  /// [line] with [trades] filling the days before its first stored price.
  static _PriceLine _withTrades(_PriceLine line, Map<int, double>? trades) {
    if (trades == null || trades.isEmpty) return line;
    final firstStored = line._days.isEmpty ? null : line._days.first;
    return _PriceLine({
      for (final e in trades.entries)
        if (firstStored == null || e.key < firstStored) e.key: e.value,
      ...line._byDay,
    });
  }

  /// Indices of the days kept out of [total]: all of them up to [max],
  /// else [max] evenly spread ones including the first and last.
  static Set<int> _sampleDays(int total, int max) {
    if (total <= max) return {for (var i = 0; i < total; i++) i};
    return {for (var k = 0; k < max; k++) (k * (total - 1) / (max - 1)).round()};
  }

  static int _max(int a, int b) => a > b ? a : b;
}
