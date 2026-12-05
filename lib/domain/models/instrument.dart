import 'asset_type.dart';

/// Where an instrument's live price comes from.
enum PriceSource { truncgil, coingecko, tefas, isyatirim, fixed }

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
    this.priceDecimals = 2,
    this.title,
  });

  /// Stable id stored in Firestore (`instrumentId`).
  final String id;
  final String name;
  final AssetType type;

  /// Quantity unit shown next to every quantity: adet, gram, USD, BTC, ₺.
  final String unit;
  final PriceSource source;

  /// Truncgil key (e.g. `GRA`), CoinGecko id (e.g. `bitcoin`), TEFAS fund
  /// code (`KLU`) or BIST ticker (`ASELS`).
  final String? sourceKey;

  /// Coins can only be bought in whole pieces.
  final bool wholeUnits;

  /// Max decimals when formatting a quantity.
  final int maxDecimals;

  /// Max decimals of a unit price: 6 for funds (5,139677 ₺), else 2 (spec §8.6).
  final int priceDecimals;

  /// Fund or company name under the code, e.g. "Kuveyt Türk Portföy Para
  /// Piyasası Katılım (TL) Fonu"; null for the fixed catalogue.
  final String? title;

  /// Funds and stocks: any TEFAS fund or BIST share, not a fixed list.
  bool get isListed => type == AssetType.fund || type == AssetType.stock;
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

const _fundPrefix = 'fund:', _stockPrefix = 'stock:';

/// A TEFAS code or BIST ticker as stored in ids: trimmed, upper case with
/// Turkish rules (i → I), letters and digits only. Null if nothing is left.
String? normaliseCode(String input) {
  final s = input
      .trim()
      .replaceAll('i', 'I')
      .replaceAll('ı', 'I')
      .replaceAll('İ', 'I')
      .toUpperCase()
      .replaceAll(RegExp('[^A-Z0-9]'), '');
  return s.isEmpty ? null : s;
}

/// `fund:KLU`; ids are stored, so never change the format.
String fundId(String code) => '$_fundPrefix$code';

/// `stock:ASELS`.
String stockId(String ticker) => '$_stockPrefix$ticker';

/// True for a fund or stock id (`fund:KOD`, `stock:TICKER`).
bool isListedId(String id) => id.startsWith(_fundPrefix) || id.startsWith(_stockPrefix);

/// Fund: 4 decimals of units, prices to 6 decimals. Named by its code.
Instrument fundInstrument(String code, {String? title}) => Instrument(
  id: fundId(code),
  name: code,
  type: AssetType.fund,
  unit: 'pay',
  source: PriceSource.tefas,
  sourceKey: code,
  priceDecimals: 6,
  title: title,
);

/// Stock: whole shares, daily closing price. Named by its ticker.
Instrument stockInstrument(String ticker, {String? title}) => Instrument(
  id: stockId(ticker),
  name: ticker,
  type: AssetType.stock,
  unit: 'adet',
  source: PriceSource.isyatirim,
  sourceKey: ticker,
  wholeUnits: true,
  maxDecimals: 0,
  title: title,
);

/// The fixed catalogue, or a fund / stock built from its prefixed id. [title]
/// names a fund or stock (stored on the holding); the popular lists below
/// supply one when it is not given.
Instrument instrumentById(String id, {String? title}) {
  if (id.startsWith(_fundPrefix)) {
    final code = id.substring(_fundPrefix.length);
    return fundInstrument(code, title: title ?? _popular[id]?.title);
  }
  if (id.startsWith(_stockPrefix)) {
    final ticker = id.substring(_stockPrefix.length);
    return stockInstrument(ticker, title: title ?? _popular[id]?.title);
  }
  final i = _byId[id];
  if (i == null) throw ArgumentError('Unknown instrument: $id');
  return i;
}

/// S4 step 2 list: the fixed catalogue, or for funds and stocks a short list
/// of popular ones (search covers the rest).
Iterable<Instrument> instrumentsOfType(AssetType type) => switch (type) {
  AssetType.fund => popularFunds,
  AssetType.stock => popularStocks,
  _ => instruments.where((i) => i.type == type),
};

/// Widely held TEFAS funds, titles as TEFAS lists them (title-cased).
final popularFunds = <Instrument>[
  fundInstrument('AFT', title: 'Ak Portföy Yeni Teknolojiler Yabancı Hisse Senedi Fonu'),
  fundInstrument(
    'TTE',
    title: 'İş Portföy BIST Teknoloji Ağırlık Sınırlamalı Endeksi Hisse Senedi (TL) Fonu',
  ),
  fundInstrument('MAC', title: 'Marmara Capital Portföy Hisse Senedi (TL) Fonu'),
  fundInstrument('IPB', title: 'İstanbul Portföy Birinci Değişken Fon'),
  fundInstrument('YAC', title: 'Yapı Kredi Portföy İkinci Fon Sepeti Fonu'),
  fundInstrument('KLU', title: 'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu'),
];

/// Widely held Borsa İstanbul shares.
final popularStocks = <Instrument>[
  stockInstrument('THYAO', title: 'Türk Hava Yolları'),
  stockInstrument('ASELS', title: 'Aselsan'),
  stockInstrument('GARAN', title: 'Garanti BBVA'),
  stockInstrument('BIMAS', title: 'BİM Birleşik Mağazalar'),
  stockInstrument('KCHOL', title: 'Koç Holding'),
  stockInstrument('TUPRS', title: 'Tüpraş'),
  stockInstrument('EREGL', title: 'Ereğli Demir Çelik'),
  stockInstrument('SISE', title: 'Şişecam'),
];

final _popular = {
  for (final i in [...popularFunds, ...popularStocks]) i.id: i,
};

/// One TEFAS fund in the search list.
class FundInfo {
  const FundInfo({required this.code, required this.title, this.category = ''});

  final String code;

  /// Title-cased name, e.g. "Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu".
  final String title;

  /// TEFAS umbrella, e.g. "Hisse Senedi Şemsiye Fonu".
  final String category;
}
