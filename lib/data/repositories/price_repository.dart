import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';

/// Prices in ₺. Implementations:
/// - [SamplePriceRepository] — fixed prices from the design (stage 1)
/// - `LivePriceRepository` — Truncgil + CoinGecko with fallbacks (stage 2+)
abstract class PriceRepository {
  /// Last known prices — shown instantly on app start.
  Future<PriceSnapshot> loadCached();

  /// Fetches every instrument's price. Never throws: instruments that could
  /// not be fetched keep their last known price and are listed in
  /// [PriceSnapshot.failed].
  Future<PriceSnapshot> refresh();

  /// Daily ₺ history for one instrument (charts, past-date prices).
  Future<PriceHistory> history(String instrumentId, {DateTime? from});

  /// Downloads / appends history (stage 4, US-7.2).
  Future<void> syncHistory();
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
  };

  PriceSnapshot get _snapshot => PriceSnapshot(prices: prices, asOf: DateTime.now());

  @override
  Future<PriceSnapshot> loadCached() async => _snapshot;

  @override
  Future<PriceSnapshot> refresh() async {
    await Future<void>.delayed(const Duration(milliseconds: 600)); // feel the spinner
    return _snapshot;
  }

  @override
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async =>
      PriceHistory(instrumentId, const {});

  @override
  Future<void> syncHistory() async {}
}

/// Every priced instrument must have a sample price.
bool get samplePricesComplete => instruments
    .where((i) => i.source != PriceSource.fixed)
    .every((i) => SamplePriceRepository.prices.containsKey(i.id));
