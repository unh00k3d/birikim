/// Latest known ₺ price per instrument.
class PriceSnapshot {
  const PriceSnapshot({
    required this.prices,
    required this.asOf,
    this.failed = const {},
    this.lastKnownAt = const {},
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

  double? operator [](String instrumentId) => instrumentId == 'TRY' ? 1 : prices[instrumentId];

  /// This snapshot with [more] prices added, e.g. a fund fetched on demand;
  /// those instruments no longer count as failed.
  PriceSnapshot withPrices(Map<String, double> more) => more.isEmpty
      ? this
      : PriceSnapshot(
          prices: {...prices, ...more},
          asOf: asOf,
          failed: failed.difference(more.keys.toSet()),
          lastKnownAt: {...lastKnownAt}..removeWhere((id, _) => more.containsKey(id)),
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
