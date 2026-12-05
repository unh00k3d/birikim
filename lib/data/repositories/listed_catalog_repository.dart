import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';
import '../remote/stock_api.dart';
import '../remote/tefas_api.dart';
import 'price_repository.dart';

/// Finds funds and stocks for S4's search: the TEFAS fund list and BIST
/// ticker checks. Implementations:
/// - [SampleListedCatalog] — the popular lists and sample prices (stage 1 runs)
/// - [LiveListedCatalog] — TEFAS and İş Yatırım (stage 3+)
abstract class ListedCatalogRepository {
  /// Every fund on TEFAS. Throws when it can't be fetched.
  Future<List<FundInfo>> funds();

  /// The last close of [ticker], or null if no such share exists. Throws when
  /// the check itself fails (no network), so that isn't reported as unknown.
  Future<ListedPrice?> stockClose(String ticker);
}

/// TEFAS's fund list, kept in memory for a day; İş Yatırım for tickers.
class LiveListedCatalog implements ListedCatalogRepository {
  LiveListedCatalog({TefasApi? tefas, StockApi? stocks, DateTime Function()? now})
    : _tefas = tefas ?? TefasApi(),
      _stocks = stocks ?? StockApi(),
      _now = now ?? DateTime.now;

  final TefasApi _tefas;
  final StockApi _stocks;
  final DateTime Function() _now;

  static const maxAge = Duration(days: 1);
  ({List<FundInfo> funds, DateTime at})? _cache;
  Future<List<FundInfo>>? _loading;

  @override
  Future<List<FundInfo>> funds() async {
    final c = _cache;
    if (c != null && _now().difference(c.at) < maxAge) return c.funds;
    return _loading ??= _tefas
        .fetchFundList()
        .then((list) {
          _cache = (funds: list, at: _now());
          return list;
        })
        .whenComplete(() => _loading = null);
  }

  @override
  Future<ListedPrice?> stockClose(String ticker) => _stocks.fetchLatest(ticker);
}

/// Works offline: the popular funds and stocks with their sample prices.
class SampleListedCatalog implements ListedCatalogRepository {
  @override
  Future<List<FundInfo>> funds() async => [
    for (final i in popularFunds) FundInfo(code: i.sourceKey!, title: i.title ?? i.name),
  ];

  @override
  Future<ListedPrice?> stockClose(String ticker) async {
    final p = SamplePriceRepository.prices[stockId(ticker)];
    final now = DateTime.now();
    return p == null ? null : ListedPrice(p, DateTime.utc(now.year, now.month, now.day - 1));
  }
}
