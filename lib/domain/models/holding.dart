import 'asset_type.dart';
import 'day.dart';
import 'instrument.dart';

/// One holding of the user. Market holdings accumulate transactions; each
/// bank deposit is its own holding with fixed terms (spec §3).
sealed class Holding {
  const Holding({required this.id});

  final String id;

  AssetType get type;
  String get displayName;

  Map<String, Object?> toMap();

  static Holding fromMap(String id, Map<String, Object?> m) => switch (m['kind']) {
    'deposit' => DepositHolding(
      id: id,
      bank: m['bank'] as String,
      principal: (m['principal'] as num).toDouble(),
      ratePct: (m['ratePct'] as num).toDouble(),
      startDate: parseDay(m['startDate'] as String),
      termDays: (m['termDays'] as num).toInt(),
      note: m['note'] as String? ?? '',
    ),
    _ => MarketHolding(
      id: id,
      instrumentId: m['instrumentId'] as String,
      title: m['title'] as String?,
    ),
  };
}

/// Gold, FX, crypto or TL cash. Quantity and cost come from its transactions.
class MarketHolding extends Holding {
  const MarketHolding({required super.id, required this.instrumentId, this.title});

  final String instrumentId;

  /// Fund or company name, for funds and stocks picked through search.
  final String? title;

  Instrument get instrument => instrumentById(instrumentId, title: title);

  @override
  AssetType get type => instrument.type;

  @override
  String get displayName => instrument.name;

  @override
  Map<String, Object?> toMap() => {
    'kind': 'market',
    'instrumentId': instrumentId,
    if (title != null) 'title': title,
  };
}

/// A time deposit (vadeli mevduat), valued from its terms (spec §8.4).
class DepositHolding extends Holding {
  const DepositHolding({
    required super.id,
    required this.bank,
    required this.principal,
    required this.ratePct,
    required this.startDate,
    required this.termDays,
    this.note = '',
  });

  final String bank;

  /// ₺
  final double principal;

  /// Annual gross interest rate, e.g. 42.0
  final double ratePct;
  final DateTime startDate;
  final int termDays;
  final String note;

  DateTime get maturityDate => startDate.add(Duration(days: termDays));

  @override
  AssetType get type => AssetType.deposit;

  @override
  String get displayName => '$bank mevduat';

  @override
  Map<String, Object?> toMap() => {
    'kind': 'deposit',
    'instrumentId': depositInstrumentId,
    'bank': bank,
    'principal': principal,
    'ratePct': ratePct,
    'startDate': isoDay(startDate),
    'termDays': termDays,
    'note': note,
  };
}
