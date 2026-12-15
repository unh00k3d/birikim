import 'dart:async';
import 'dart:developer' show log;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/inflation_repository.dart';
import '../../data/repositories/local_data_import.dart';
import '../../data/repositories/portfolio_repository.dart';
import '../../data/repositories/price_repository.dart';
import '../../domain/models/chart_range.dart';
import '../../domain/models/day.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/models/price_snapshot.dart';
import '../../domain/models/tufe_series.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../../domain/services/price_series.dart';
import '../../domain/services/value_series.dart';

enum PriceStatus { live, refreshing, offline, stale, partialFailure }

/// How a price refresh ended, so the screen can confirm it (US-2.5).
enum RefreshOutcome {
  /// New prices arrived (some instruments may still have failed).
  updated,

  /// No held instrument could be priced; the last known prices stay.
  failed,

  /// Not attempted: the device is offline.
  offline,
}

/// App-level portfolio state for the signed-in user: holdings, transactions,
/// prices, TÜFE and connectivity, plus everything derived from them (spec §8).
/// Screens read from here; form screens have their own ViewModels.
class PortfolioViewModel extends ChangeNotifier {
  PortfolioViewModel({
    required this.uid,
    required PortfolioRepository portfolio,
    required this.prices,
    required InflationRepository inflation,
    Connectivity? connectivity,
    this._localImport,
  }) : _portfolio = portfolio,
       _connectivity = connectivity ?? Connectivity() {
    _subs.addAll([
      portfolio.watchHoldings(uid).listen((h) {
        holdings = h;
        loaded = true;
        _recompute();
        _fetchMissingListed(); // e.g. a fund added on another device
        _loadHistories();
      }),
      portfolio.watchTransactions(uid).listen((t) {
        transactions = t;
        _trackPendingSync();
        _recompute();
      }),
      portfolio.writeErrors.listen((_) => _writeFailures.add(null)),
      inflation.watch().listen((t) {
        tufe = t;
        _recompute();
      }),
      _connectivity.onConnectivityChanged.listen((r) {
        final wasOffline = offline;
        offline = r.every((c) => c == ConnectivityResult.none);
        _trackPendingSync();
        notifyListeners();
        if (wasOffline && !offline) refreshPrices();
      }),
    ]);
    _init();
  }

  final String uid;
  final PortfolioRepository _portfolio;
  final PriceRepository prices;
  final Connectivity _connectivity;
  final _subs = <StreamSubscription<Object?>>[];
  final _writeFailures = StreamController<void>.broadcast();
  final _pendingSynced = StreamController<void>.broadcast();
  final _imported = StreamController<int>.broadcast();
  final LocalDataImport? _localImport;

  /// True while changes saved offline wait for the server.
  bool _pendingFromOffline = false;
  Future<RefreshOutcome>? _inFlight;
  bool _disposed = false;

  /// Funds and stocks picked on S4 but maybe not held yet: they are priced
  /// with every refresh so S5's prefill doesn't lose its price.
  final _watched = <String>{};

  /// Funds and stocks being fetched on their own right now.
  final _fetchingListed = <String>{};

  List<Holding> holdings = const [];
  List<PortfolioTransaction> transactions = const [];
  PriceSnapshot priceSnapshot = PriceSnapshot.empty;
  TufeSeries tufe = TufeSeries.empty;
  bool offline = false;
  bool refreshing = false;

  /// True once the first holdings snapshot arrived (avoid flashing the empty state).
  bool loaded = false;

  Map<String, HoldingResult> results = const {};

  /// Stored daily prices of the held instruments and the display-unit
  /// rates, for the value chart (US-2.6).
  Map<String, PriceHistory> _histories = const {};
  Set<String>? _historyIds;
  final _seriesCache = <(ChartRange, DisplayUnit, bool), ValueSeries>{};
  final _priceSeriesCache = <(String, ChartRange), PriceSeries>{};

  /// The day the cached series end on; a new day drops them.
  DateTime? _cacheDay;
  PortfolioSummary? summary;

  PortfolioRepository get repository => _portfolio;

  /// A save that already showed as done was rejected by the server and
  /// rolled back (saves don't wait for the server, see PortfolioRepository).
  Stream<void> get writeFailures => _writeFailures.stream;

  /// Changes saved while offline reached the server after the connection
  /// came back ("Bağlantı geldi — bekleyen işlemler senkronize edildi.").
  /// Online saves are pending only for a moment and don't count.
  Stream<void> get pendingSynced => _pendingSynced.stream;

  /// How many holdings were moved from the device into the account, once
  /// that is done (on the first sign-in after using the app without one).
  Stream<int> get imported => _imported.stream;

  bool get isEmpty => loaded && holdings.isEmpty;
  bool get hasPendingSync => transactions.any((t) => t.pendingSync);

  /// True once a price snapshot (cached or fresh) is on hand.
  bool get hasPrices => priceSnapshot.prices.isNotEmpty;

  /// True if [h]'s live price could not be fetched (its last known price is
  /// used, if any). A sold-out holding needs no price, so it is never flagged.
  bool priceFailed(Holding h) =>
      h is MarketHolding &&
      priceSnapshot.failed.contains(h.instrumentId) &&
      results[h.id]?.quantity != 0;

  /// When the last known price of a failed holding was fetched, if known.
  DateTime? lastPriceAt(Holding h) =>
      h is MarketHolding ? priceSnapshot.lastKnownAt[h.instrumentId] : null;

  /// Number of the user's holdings whose live price could not be fetched.
  int get failedHoldingCount => holdings.where(priceFailed).length;

  PriceStatus get status {
    if (offline) return PriceStatus.offline;
    if (refreshing) return PriceStatus.refreshing;
    if (priceSnapshot.isStale(DateTime.now())) return PriceStatus.stale;
    if (priceSnapshot.failed.isNotEmpty) return PriceStatus.partialFailure;
    return PriceStatus.live;
  }

  Future<void> _init() async {
    unawaited(_importFromDevice());
    offline = (await _connectivity.checkConnectivity()).every((c) => c == ConnectivityResult.none);
    _trackPendingSync(); // e.g. started offline with changes saved earlier
    priceSnapshot = await prices.loadCached();
    if (_disposed) return;
    _recompute();
    if (!offline) await refreshPrices();
  }

  Future<void> _importFromDevice() async {
    final import = _localImport;
    if (import == null) return;
    try {
      final n = await import.run(uid);
      if (n > 0 && !_disposed) _imported.add(n);
    } catch (e, s) {
      // The device keeps its copy; the next start tries again.
      log('Importing the device portfolio failed', error: e, stackTrace: s);
    }
  }

  /// ↻ / pull-to-refresh. Keeps last values visible while loading. Calls
  /// made while a refresh runs share it, so every caller waits for the
  /// prices that are actually on screen.
  Future<RefreshOutcome> refreshPrices() {
    if (offline) return Future.value(RefreshOutcome.offline);
    return _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
  }

  Future<RefreshOutcome> _refresh() async {
    refreshing = true;
    notifyListeners();
    try {
      final listed = _listedIds;
      final snap = await prices.refresh(listed: listed);
      // With nothing cached either, keep the failures so they can be shown.
      if (snap.prices.isNotEmpty || (!hasPrices && snap.failed.isNotEmpty)) {
        // A fund or stock the refresh didn't price keeps the price it had:
        // held or watched ones it failed on, and ones priced on their own
        // (S4's prefetch and ticker check, also while it ran), which it
        // doesn't ask for.
        final kept = {
          for (final e in priceSnapshot.prices.entries)
            if (isListedId(e.key) && !snap.prices.containsKey(e.key)) e.key: e.value,
        };
        priceSnapshot = PriceSnapshot(
          prices: {...snap.prices, ...kept},
          asOf: snap.asOf,
          failed: snap.failed,
          lastKnownAt: snap.lastKnownAt,
          priceDays: {
            for (final id in kept.keys) id: ?priceSnapshot.priceDays[id],
            ...snap.priceDays,
          },
        );
      }
      // Live prices arrived: time to fill in the history, held and watched
      // funds and stocks included, in the background (the repository runs
      // it at most once a day per instrument).
      if (snap.prices.keys.any((id) => !snap.failed.contains(id))) {
        _syncHistory(prices.syncHistory(listed: listed));
      }
      return _allHeldFailed(snap) ? RefreshOutcome.failed : RefreshOutcome.updated;
    } catch (_) {
      return RefreshOutcome.failed; // PriceRepository shouldn't throw; keep the old prices
    } finally {
      refreshing = false;
      _recompute();
    }
  }

  /// Held funds and stocks, plus those picked on S4 ([watchPrice]).
  Set<String> get _listedIds => {..._heldListedIds, ..._watched};

  Set<String> get _heldListedIds => {
    for (final h in holdings.whereType<MarketHolding>())
      if (h.instrument.isListed) h.instrumentId,
  };

  /// Prices a fund or stock just picked on S4, and keeps it priced on every
  /// refresh; S5 prefills the price once it arrives. Its history is
  /// downloaded too, so a past-dated first purchase gets a price.
  void watchPrice(String instrumentId) {
    _watched.add(instrumentId);
    _fetchMissingListed();
    if (!offline) {
      _syncHistory(prices.syncHistory(listed: {instrumentId}, catalogue: false));
    }
  }

  /// Tells the listeners when a history download ends, so an open S5 can
  /// look up a past date's price again.
  void _syncHistory(Future<void> sync) => unawaited(
    sync
        .then((_) {
          notifyListeners();
          return _loadHistories(force: true);
        })
        .catchError((Object _) {}),
  );

  /// Instruments whose history the value chart needs: held market
  /// instruments (not TL cash) and the dollar and gram gold rates.
  Set<String> get _chartIds => {
    usdId,
    gramGoldId,
    for (final h in holdings.whereType<MarketHolding>())
      if (h.instrumentId != cashInstrumentId) h.instrumentId,
  };

  /// Reads the stored histories of [_chartIds], when they changed or
  /// with [force] (a download ended).
  Future<void> _loadHistories({bool force = false}) async {
    final ids = _chartIds;
    if (!force && setEquals(ids, _historyIds)) return;
    _historyIds = ids;
    try {
      final loaded = await Future.wait(ids.map((id) => prices.history(id)));
      if (_disposed || !setEquals(ids, _historyIds)) return;
      _histories = {for (final h in loaded) h.instrumentId: h};
      _seriesCache.clear();
      _priceSeriesCache.clear();
      notifyListeners();
    } catch (e, s) {
      log('Reading the price history failed', error: e, stackTrace: s);
      // The next holdings event reads them again.
      if (setEquals(ids, _historyIds)) _historyIds = null;
    }
  }

  /// Adds fund or stock prices found elsewhere, e.g. by S4's ticker check.
  void addListedPrices(Map<String, ListedPrice> got) {
    if (got.isEmpty) return;
    priceSnapshot = priceSnapshot.withPrices(got);
    _recompute();
  }

  /// Prices the funds or stocks an S4 list shows, once, without keeping them
  /// in later refreshes.
  Future<void> prefetchPrices(Iterable<String> instrumentIds) =>
      _fetchMissingListed(instrumentIds.toSet());

  /// Fetches the funds and stocks in [only] (default: held and watched ones)
  /// that have no price yet, without a full refresh.
  Future<void> _fetchMissingListed([Set<String>? only]) async {
    if (offline) return;
    final ids = (only ?? _listedIds)
        .difference(priceSnapshot.prices.keys.toSet())
        .difference(_fetchingListed);
    if (ids.isEmpty) return;
    _fetchingListed.addAll(ids);
    try {
      final got = await prices.fetchListed(ids);
      if (_disposed || got.isEmpty) return;
      priceSnapshot = priceSnapshot.withPrices(got);
      _recompute();
    } catch (_) {
      // fetchListed shouldn't throw; the next refresh tries again
    } finally {
      _fetchingListed.removeAll(ids);
    }
  }

  /// True if the user holds priced instruments and none of them got a price.
  bool _allHeldFailed(PriceSnapshot snap) {
    final held = {
      for (final h in holdings.whereType<MarketHolding>())
        if (h.instrument.source != PriceSource.fixed) h.instrumentId,
    };
    return held.isNotEmpty && snap.failed.containsAll(held);
  }

  List<PortfolioTransaction> transactionsOf(String holdingId) =>
      transactions.where((t) => t.holdingId == holdingId).toList();

  Holding? holdingById(String id) {
    for (final h in holdings) {
      if (h.id == id) return h;
    }
    return null;
  }

  MarketHolding? holdingForInstrument(String instrumentId) {
    for (final h in holdings) {
      if (h is MarketHolding && h.instrumentId == instrumentId) return h;
    }
    return null;
  }

  /// Deletes a holding with all its transactions (US-3.7). Not awaited, so
  /// an offline delete doesn't hang the screen: the streams update at once.
  void deleteHolding(String holdingId) => _portfolio.deleteHolding(uid, holdingId);

  /// Real gain of one holding in ₺ (spec §8.3), or null when it can't be
  /// computed: no price, or a cash flow before the TÜFE series starts.
  double? realGainOf(String holdingId) {
    final r = results[holdingId];
    return r == null ? null : PortfolioCalculator.realGain(r, tufe);
  }

  /// Converts a ₺ amount to [unit] at today's rates (spec §8.5).
  double? toUnit(double? valueTry, DisplayUnit unit) => PortfolioCalculator.convert(
    valueTry,
    unit,
    usdTry: priceSnapshot[usdId],
    gramGoldTry: priceSnapshot[gramGoldId],
  );

  void _trackPendingSync() {
    if (hasPendingSync) {
      if (offline) _pendingFromOffline = true;
    } else if (_pendingFromOffline) {
      _pendingFromOffline = false;
      if (!_pendingSynced.isClosed) _pendingSynced.add(null);
    }
  }

  void _recompute() {
    final now = DateTime.now();
    final byHolding = <Holding, HoldingResult>{
      for (final h in holdings)
        h: PortfolioCalculator.evaluate(h, transactionsOf(h.id), (id) => priceSnapshot[id], now),
    };
    results = {for (final e in byHolding.entries) e.key.id: e.value};
    summary = holdings.isEmpty ? null : PortfolioCalculator.summarize(byHolding, tufe);
    _seriesCache.clear();
    _priceSeriesCache.clear();
    notifyListeners();
  }

  /// The value chart's series (US-2.6): daily value and net invested over
  /// [range] in [unit], nominal or [real]. Memoised until the portfolio,
  /// prices, TÜFE or stored history change.
  ValueSeries valueSeries(ChartRange range, DisplayUnit unit, {required bool real}) {
    _dropCachesOnNewDay();
    return _seriesCache[(range, unit, real)] ??= ValueSeriesCalculator.compute(
      holdings: holdings,
      transactions: transactions,
      histories: _histories,
      todayPrices: priceSnapshot.prices,
      tufe: tufe,
      unit: unit,
      range: range,
      real: real,
      today: DateTime.now(),
    );
  }

  /// An app left open past midnight would keep yesterday as today.
  void _dropCachesOnNewDay() {
    final today = dayOnly(DateTime.now());
    if (today == _cacheDay) return;
    _cacheDay = today;
    _seriesCache.clear();
    _priceSeriesCache.clear();
  }

  /// The S3 price chart of a held holding's instrument (US-3.2): its
  /// stored daily ₺ prices over [range] and the holding's trades as
  /// markers. Memoised like [valueSeries].
  PriceSeries priceSeries(MarketHolding holding, ChartRange range) {
    _dropCachesOnNewDay();
    return _priceSeriesCache[(holding.id, range)] ??= PriceSeriesCalculator.compute(
      history: _histories[holding.instrumentId],
      todayPrice: priceSnapshot[holding.instrumentId],
      trades: transactionsOf(holding.id),
      range: range,
      today: DateTime.now(),
    );
  }

  /// A refresh or stream event can land after the provider is gone (e.g. on
  /// sign-out); there is no one left to tell.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final s in _subs) {
      s.cancel();
    }
    _writeFailures.close();
    _pendingSynced.close();
    _imported.close();
    super.dispose();
  }
}
