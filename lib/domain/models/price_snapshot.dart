/// A fund or stock price and the business day it is for: funds publish
/// once a day, stocks are valued at the previous session's close.
class ListedPrice {
  const ListedPrice(this.price, this.day);

  final double price;

  /// UTC midnight of the price's day.
  final DateTime day;
}

/// A stored daily ₺ price and the day it is for (UTC midnight), e.g. the
/// price S5 prefills for a past date.
typedef DayPrice = ({double price, DateTime day});

/// Latest known ₺ price per instrument.
class PriceSnapshot {
  const PriceSnapshot({
    required this.prices,
    required this.asOf,
    this.failed = const {},
    this.lastKnownAt = const {},
    this.priceDays = const {},
  });

  static final empty = PriceSnapshot(
    prices: const {},
    asOf: DateTime.fromMillisecondsSinceEpoch(0),
  );

  /// instrumentId → price in ₺.
  final Map<String, double> prices;

  /// When the snapshot was fetched.
  final DateTime asOf;

  /// Instruments whose live fetch failed; their price is the last known one.
  final Set<String> failed;

  /// For failed instruments: when their last known price was fetched.
  final Map<String, DateTime> lastKnownAt;

  /// Funds and stocks: the day their price is for (spec §3).
  final Map<String, DateTime> priceDays;

  double? operator [](String instrumentId) => instrumentId == 'TRY' ? 1 : prices[instrumentId];

  /// This snapshot with [more] prices added, e.g. a fund fetched on demand;
  /// those instruments no longer count as failed.
  PriceSnapshot withPrices(Map<String, ListedPrice> more) => more.isEmpty
      ? this
      : PriceSnapshot(
          prices: {...prices, for (final e in more.entries) e.key: e.value.price},
          asOf: asOf,
          failed: failed.difference(more.keys.toSet()),
          lastKnownAt: {...lastKnownAt}..removeWhere((id, _) => more.containsKey(id)),
          priceDays: {...priceDays, for (final e in more.entries) e.key: e.value.day},
        );

  bool isStale(DateTime now) => now.difference(asOf) > const Duration(hours: 24);
}

/// Daily ₺ prices for one instrument, used by both charts.
class PriceHistory {
  const PriceHistory(this.instrumentId, this.byDay);

  final String instrumentId;

  /// `YYYY-MM-DD` → price in ₺, sorted ascending.
  final Map<String, double> byDay;
}
