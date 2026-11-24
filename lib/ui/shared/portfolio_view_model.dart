import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/inflation_repository.dart';
import '../../data/repositories/portfolio_repository.dart';
import '../../data/repositories/price_repository.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/models/price_snapshot.dart';
import '../../domain/models/tufe_series.dart';
import '../../domain/services/portfolio_calculator.dart';

enum PriceStatus { live, refreshing, offline, stale, partialFailure }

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
  }) : _portfolio = portfolio,
       _connectivity = connectivity ?? Connectivity() {
    _subs.addAll([
      portfolio.watchHoldings(uid).listen((h) {
        holdings = h;
        loaded = true;
        _recompute();
      }),
      portfolio.watchTransactions(uid).listen((t) {
        transactions = t;
        _recompute();
      }),
      inflation.watch().listen((t) {
        tufe = t;
        _recompute();
      }),
      _connectivity.onConnectivityChanged.listen((r) {
        final wasOffline = offline;
        offline = r.every((c) => c == ConnectivityResult.none);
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

  List<Holding> holdings = const [];
  List<PortfolioTransaction> transactions = const [];
  PriceSnapshot priceSnapshot = PriceSnapshot.empty;
  TufeSeries tufe = TufeSeries.empty;
  bool offline = false;
  bool refreshing = false;

  /// True once the first holdings snapshot arrived (avoid flashing the empty state).
  bool loaded = false;

  Map<String, HoldingResult> results = const {};
  PortfolioSummary? summary;

  PortfolioRepository get repository => _portfolio;
  bool get isEmpty => loaded && holdings.isEmpty;
  bool get hasPendingSync => transactions.any((t) => t.pendingSync);

  /// True once a price snapshot (cached or fresh) is on hand.
  bool get hasPrices => priceSnapshot.prices.isNotEmpty;

  /// True if [h]'s live price could not be fetched (its last known price is used).
  bool priceFailed(Holding h) =>
      h is MarketHolding && priceSnapshot.failed.contains(h.instrumentId);

  /// When the last known price of a failed holding was fetched, if known.
  DateTime? lastPriceAt(Holding h) =>
      h is MarketHolding ? priceSnapshot.lastKnownAt[h.instrumentId] : null;

  /// Number of the user's holdings whose live price could not be fetched.
  int get failedHoldingCount => holdings.where(priceFailed).length;

  PriceStatus get status {
    if (refreshing) return PriceStatus.refreshing;
    if (offline) return PriceStatus.offline;
    if (priceSnapshot.isStale(DateTime.now())) return PriceStatus.stale;
    if (priceSnapshot.failed.isNotEmpty) return PriceStatus.partialFailure;
    return PriceStatus.live;
  }

  Future<void> _init() async {
    offline = (await _connectivity.checkConnectivity()).every((c) => c == ConnectivityResult.none);
    priceSnapshot = await prices.loadCached();
    _recompute();
    if (!offline) await refreshPrices();
  }

  /// ↻ / pull-to-refresh. Keeps last values visible while loading.
  Future<void> refreshPrices() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    final snap = await prices.refresh();
    if (snap.prices.isNotEmpty) priceSnapshot = snap;
    refreshing = false;
    _recompute();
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

  void _recompute() {
    final now = DateTime.now();
    final byHolding = <Holding, HoldingResult>{
      for (final h in holdings)
        h: PortfolioCalculator.evaluate(h, transactionsOf(h.id), (id) => priceSnapshot[id], now),
    };
    results = {for (final e in byHolding.entries) e.key.id: e.value};
    summary = holdings.isEmpty ? null : PortfolioCalculator.summarize(byHolding, tufe);
    notifyListeners();
  }

  // TODO(US-2.6): chart series — daily total value and net invested for the
  // selected range, converted per day (§8.5) and optionally restated (§8.3).

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
