import '../../domain/models/instrument.dart';
import '../local/app_database.dart';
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

/// TEFAS's fund list, kept for a day in memory and, when [db] is set
/// (stage 4), in sqflite, so search works offline and after a restart;
/// İş Yatırım for tickers.
class LiveListedCatalog implements ListedCatalogRepository {
  LiveListedCatalog({this.db, TefasApi? tefas, StockApi? stocks, DateTime Function()? now})
    : _tefas = tefas ?? TefasApi(),
      _stocks = stocks ?? StockApi(),
      _now = now ?? DateTime.now;

  final AppDatabase? db;
  final TefasApi _tefas;
  final StockApi _stocks;
  final DateTime Function() _now;

  static const maxAge = Duration(days: 1);
  ({List<FundInfo> funds, DateTime at})? _cache;
  Future<List<FundInfo>>? _loading;

  bool _fresh(DateTime at) => _now().difference(at) < maxAge;

  /// From memory or sqflite while under a day old, else from TEFAS. When
  /// TEFAS can't be reached, an older stored list is better than none.
  @override
  Future<List<FundInfo>> funds() async {
    final c = _cache;
    if (c != null && _fresh(c.at)) return c.funds;
    return _loading ??= _load().whenComplete(() => _loading = null);
  }

  Future<List<FundInfo>> _load() async {
    final stored = await _readStored();
    if (stored != null && _fresh(stored.at)) return (_cache = stored).funds;
    try {
      final list = await _tefas.fetchFundList();
      // TEFAS has about a thousand funds: an empty answer is a failure, not
      // a reason to drop the stored list.
      if (list.isEmpty) throw const FormatException('TEFAS returned no funds');
      final at = _now();
      _cache = (funds: list, at: at);
      try {
        await db?.saveFundCatalog(list, at);
      } catch (_) {
        // the list is still kept in memory
      }
      return list;
    } catch (_) {
      if (stored != null) return stored.funds;
      rethrow;
    }
  }

  Future<({List<FundInfo> funds, DateTime at})?> _readStored() async {
    try {
      final row = await db?.loadFundCatalog();
      return row == null ? null : (funds: row.funds, at: row.fetchedAt);
    } catch (_) {
      return null;
    }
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
