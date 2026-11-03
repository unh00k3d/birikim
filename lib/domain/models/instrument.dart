import 'asset_type.dart';

/// Where an instrument's live price comes from.
enum PriceSource { truncgil, coingecko, fixed }

/// A thing the user can hold. The catalogue is fixed (spec §3).
class Instrument {
  const Instrument({
    required this.id,
    required this.name,
    required this.type,
    required this.unit,
    required this.source,
    this.sourceKey,
    this.wholeUnits = false,
    this.maxDecimals = 4,
  });

  /// Stable id stored in Firestore (`instrumentId`).
  final String id;
  final String name;
  final AssetType type;

  /// Quantity unit shown next to every quantity: adet, gram, USD, BTC, ₺.
  final String unit;
  final PriceSource source;

  /// Truncgil key (e.g. `GRA`) or CoinGecko id (e.g. `bitcoin`).
  final String? sourceKey;

  /// Coins can only be bought in whole pieces.
  final bool wholeUnits;

  /// Max decimals when formatting a quantity.
  final int maxDecimals;
}

/// Id of the deposit pseudo-instrument (deposits have no market price).
const depositInstrumentId = 'deposit';

/// Id of Turkish lira cash.
const cashInstrumentId = 'TRY';

/// Id of the instrument used for the gram-gold display unit.
const gramGoldId = 'gram';

/// Id of the instrument used for the dollar display unit.
const usdId = 'USD';

const instruments = <Instrument>[
  // Gold & metals — Truncgil keys.
  Instrument(
    id: 'gram',
    name: 'Gram altın',
    type: AssetType.gold,
    unit: 'gram',
    source: PriceSource.truncgil,
    sourceKey: 'GRA',
  ),
  Instrument(
    id: 'ceyrek',
    name: 'Çeyrek altın',
    type: AssetType.gold,
    unit: 'adet',
    source: PriceSource.truncgil,
    sourceKey: 'CEYREKALTIN',
    wholeUnits: true,
    maxDecimals: 0,
  ),
  Instrument(
    id: 'yarim',
    name: 'Yarım altın',
    type: AssetType.gold,
    unit: 'adet',
    source: PriceSource.truncgil,
    sourceKey: 'YARIMALTIN',
    wholeUnits: true,
    maxDecimals: 0,
  ),
  Instrument(
    id: 'tam',
    name: 'Tam altın',
    type: AssetType.gold,
    unit: 'adet',
    source: PriceSource.truncgil,
    sourceKey: 'TAMALTIN',
    wholeUnits: true,
    maxDecimals: 0,
  ),
  Instrument(
    id: 'cumhuriyet',
    name: 'Cumhuriyet altını',
    type: AssetType.gold,
    unit: 'adet',
    source: PriceSource.truncgil,
    sourceKey: 'CUMHURIYETALTINI',
    wholeUnits: true,
    maxDecimals: 0,
  ),
  Instrument(
    id: 'bilezik',
    name: '22 ayar bilezik',
    type: AssetType.gold,
    unit: 'gram',
    source: PriceSource.truncgil,
    sourceKey: 'YIA',
  ),
  Instrument(
    id: 'gumus',
    name: 'Gram gümüş',
    type: AssetType.gold,
    unit: 'gram',
    source: PriceSource.truncgil,
    sourceKey: 'GUMUS',
  ),
  // Foreign currency — Truncgil keys.
  Instrument(
    id: 'USD',
    name: 'ABD doları',
    type: AssetType.fx,
    unit: 'USD',
    source: PriceSource.truncgil,
    sourceKey: 'USD',
  ),
  Instrument(
    id: 'EUR',
    name: 'Euro',
    type: AssetType.fx,
    unit: 'EUR',
    source: PriceSource.truncgil,
    sourceKey: 'EUR',
  ),
  Instrument(
    id: 'GBP',
    name: 'İngiliz sterlini',
    type: AssetType.fx,
    unit: 'GBP',
    source: PriceSource.truncgil,
    sourceKey: 'GBP',
  ),
  // Crypto — CoinGecko ids.
  Instrument(
    id: 'BTC',
    name: 'Bitcoin',
    type: AssetType.crypto,
    unit: 'BTC',
    source: PriceSource.coingecko,
    sourceKey: 'bitcoin',
    maxDecimals: 8,
  ),
  Instrument(
    id: 'ETH',
    name: 'Ethereum',
    type: AssetType.crypto,
    unit: 'ETH',
    source: PriceSource.coingecko,
    sourceKey: 'ethereum',
    maxDecimals: 8,
  ),
  Instrument(
    id: 'USDT',
    name: 'Tether',
    type: AssetType.crypto,
    unit: 'USDT',
    source: PriceSource.coingecko,
    sourceKey: 'tether',
    maxDecimals: 8,
  ),
  Instrument(
    id: 'SOL',
    name: 'Solana',
    type: AssetType.crypto,
    unit: 'SOL',
    source: PriceSource.coingecko,
    sourceKey: 'solana',
    maxDecimals: 8,
  ),
  Instrument(
    id: 'XRP',
    name: 'XRP',
    type: AssetType.crypto,
    unit: 'XRP',
    source: PriceSource.coingecko,
    sourceKey: 'ripple',
    maxDecimals: 8,
  ),
  Instrument(
    id: 'AVAX',
    name: 'Avalanche',
    type: AssetType.crypto,
    unit: 'AVAX',
    source: PriceSource.coingecko,
    sourceKey: 'avalanche-2',
    maxDecimals: 8,
  ),
  // Cash.
  Instrument(
    id: cashInstrumentId,
    name: 'Türk lirası',
    type: AssetType.cash,
    unit: '₺',
    source: PriceSource.fixed,
    maxDecimals: 2,
  ),
];

final _byId = {for (final i in instruments) i.id: i};

Instrument instrumentById(String id) {
  final i = _byId[id];
  if (i == null) throw ArgumentError('Unknown instrument: $id');
  return i;
}

Iterable<Instrument> instrumentsOfType(AssetType type) => instruments.where((i) => i.type == type);
