import 'day.dart';

enum TxSide { buy, sell }

/// A buy or sell of a market holding (spec §5 S5).
class PortfolioTransaction {
  const PortfolioTransaction({
    required this.id,
    required this.holdingId,
    required this.date,
    required this.side,
    required this.quantity,
    required this.price,
    this.fee = 0,
    this.note = '',
    this.createdAt,
    this.pendingSync = false,
  });

  final String id;
  final String holdingId;

  /// Calendar day of the trade (UTC midnight).
  final DateTime date;
  final TxSide side;
  final double quantity;

  /// Unit price in ₺.
  final double price;

  /// Commission in ₺ (added to buys, deducted from sells).
  final double fee;
  final String note;

  /// Tie-breaker for same-day transactions.
  final DateTime? createdAt;

  /// True while the write is only in the local Firestore cache.
  final bool pendingSync;

  bool get isBuy => side == TxSide.buy;

  /// Money in (positive, buys) or out (negative, sells), in ₺ (spec §8.2).
  double get cashFlow => isBuy ? quantity * price + fee : -(quantity * price - fee);

  Map<String, Object?> toMap() => {
    'holdingId': holdingId,
    'date': isoDay(date),
    'side': side.name,
    'quantity': quantity,
    'price': price,
    'fee': fee,
    'note': note,
  };

  factory PortfolioTransaction.fromMap(
    String id,
    Map<String, Object?> m, {
    DateTime? createdAt,
    bool pendingSync = false,
  }) => PortfolioTransaction(
    id: id,
    holdingId: m['holdingId'] as String,
    date: parseDay(m['date'] as String),
    side: TxSide.values.byName(m['side'] as String),
    quantity: (m['quantity'] as num).toDouble(),
    price: (m['price'] as num).toDouble(),
    fee: (m['fee'] as num?)?.toDouble() ?? 0,
    note: m['note'] as String? ?? '',
    createdAt: createdAt,
    pendingSync: pendingSync,
  );

  PortfolioTransaction copyWith({
    String? holdingId,
    DateTime? date,
    TxSide? side,
    double? quantity,
    double? price,
    double? fee,
    String? note,
  }) => PortfolioTransaction(
    id: id,
    holdingId: holdingId ?? this.holdingId,
    date: date ?? this.date,
    side: side ?? this.side,
    quantity: quantity ?? this.quantity,
    price: price ?? this.price,
    fee: fee ?? this.fee,
    note: note ?? this.note,
    createdAt: createdAt,
    pendingSync: pendingSync,
  );
}

/// Sorts by date, then creation order (spec §8.1). A write still waiting on
/// the device for its server time (no `createdAt` yet) is the newest of its
/// day; rows that still tie keep their order in [txs].
List<PortfolioTransaction> sortedByDate(Iterable<PortfolioTransaction> txs) {
  final indexed = txs.indexed.toList();
  indexed.sort((a, b) {
    final (i, x) = a;
    final (j, y) = b;
    var c = x.date.compareTo(y.date);
    if (c == 0) c = _compareCreated(x.createdAt, y.createdAt);
    return c != 0 ? c : i.compareTo(j);
  });
  return [for (final (_, t) in indexed) t];
}

int _compareCreated(DateTime? a, DateTime? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => 1,
  (_, null) => -1,
  (final a?, final b?) => a.compareTo(b),
};
