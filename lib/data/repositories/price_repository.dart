import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';

/// Prices in ₺. Implementations:
/// - [SamplePriceRepository] — fixed prices from the design (stage 1)
/// - `LivePriceRepository` — Truncgil + CoinGecko with fallbacks (stage 2+)
abstract class PriceRepository {
  /// Last known prices — shown instantly on app start.
  Future<PriceSnapshot> loadCached();

  /// Fetches every catalogue instrument's price, plus the funds and stocks
  /// in [listed] (`fund:KLU`, `stock:ASELS`). Never throws: instruments that
  /// could not be fetched keep their last known price and are listed in
  /// [PriceSnapshot.failed].
  Future<PriceSnapshot> refresh({Set<String> listed = const {}});

  /// Fetches only the funds and stocks in [ids], e.g. one just picked on S4,
  /// with the day each price is for. Ids that could not be fetched are left
  /// out. Never throws.
  Future<Map<String, ListedPrice>> fetchListed(Set<String> ids);

  /// Daily ₺ history for one instrument (charts, past-date prices).
  Future<PriceHistory> history(String instrumentId, {DateTime? from});

  /// The ₺ price of [instrumentId] on a past [day] from the stored
  /// history, or on the nearest earlier stored day within a week (weekends,
  /// holidays, a missed download), with the day it is for. Null without
  /// such a price (no history). Never throws.
  Future<DayPrice?> priceOn(String instrumentId, DateTime day);

  /// Downloads the missing daily history (US-7.2) of the catalogue
  /// instruments and of the funds and stocks in [listed] (US-7.7), at most
  /// once a day each; a no-op without a local database. Slow (rate-limited
  /// sources), so don't await it on the UI path. With [catalogue] false,
  /// only the funds and stocks, e.g. one just picked, so the returned
  /// future doesn't wait for the catalogue's slow run. Never throws.
  Future<void> syncHistory({Set<String> listed = const {}, bool catalogue = true});
}

/// The prototype's prices on 21.10.2026 — lets the UI be built offline,
/// without any API. No history.
class SamplePriceRepository implements PriceRepository {
  static const prices = {
    'gram': 6410.0,
    'ceyrek': 10480.0,
    'yarim': 20960.0,
    'tam': 41750.0,
    'cumhuriyet': 43100.0,
    'bilezik': 5890.0,
    'gumus': 78.4,
    'USD': 46.85,
    'EUR': 54.2,
    'GBP': 62.4,
    'BTC': 5150000.0,
    'ETH': 184000.0,
    'USDT': 46.9,
    'SOL': 8650.0,
    'XRP': 118.0,
    'AVAX': 1320.0,
    'fund:AFT': 2.184512,
    'fund:TTE': 3.052871,
    'fund:MAC': 41.268304,
    'fund:IPB': 6.912054,
    'fund:YAC': 4.375619,
    'fund:KLU': 5.139677,
    'stock:THYAO': 312.5,
    'stock:ASELS': 337.0,
    'stock:GARAN': 128.4,
    'stock:BIMAS': 548.0,
    'stock:KCHOL': 176.2,
    'stock:TUPRS': 162.9,
    'stock:EREGL': 27.86,
    'stock:SISE': 41.3,
  };

  PriceSnapshot get _snapshot => PriceSnapshot(prices: prices, asOf: DateTime.now());

  @override
  Future<PriceSnapshot> loadCached() async => _snapshot;

  @override
  Future<PriceSnapshot> refresh({Set<String> listed = const {}}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600)); // feel the spinner
    return _snapshot;
  }

  @override
  Future<Map<String, ListedPrice>> fetchListed(Set<String> ids) async {
    final now = DateTime.now();
    final yesterday = DateTime.utc(now.year, now.month, now.day - 1);
    return {
      for (final id in ids)
        if (prices[id] case final p?) id: ListedPrice(p, yesterday),
    };
  }

  @override
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async =>
      PriceHistory(instrumentId, const {});

  @override
  Future<DayPrice?> priceOn(String instrumentId, DateTime day) async => null;

  @override
  Future<void> syncHistory({Set<String> listed = const {}, bool catalogue = true}) async {}
}

/// Every priced instrument, popular funds and stocks included, must have a
/// sample price.
bool get samplePricesComplete => [...instruments, ...popularFunds, ...popularStocks]
    .where((i) => i.source != PriceSource.fixed)
    .every((i) => SamplePriceRepository.prices.containsKey(i.id));
