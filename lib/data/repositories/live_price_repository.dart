import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';
import '../local/app_database.dart';
import '../remote/coingecko_api.dart';
import '../remote/frankfurter_api.dart';
import '../remote/stock_api.dart';
import '../remote/tefas_api.dart';
import '../remote/truncgil_api.dart';
import 'price_repository.dart';

/// Live prices (stage 2+) with fallback. Order of preference per instrument:
/// 1. live API (Truncgil / CoinGecko / TEFAS / İş Yatırım)
/// 2. today's shared Firestore cache `prices/{YYYY-MM-DD}` — when [sharedCache] is set (stage 5)
/// 3. last known price — sqflite when [db] is set (stage 4), else memory;
///    funds and stocks keep the day their price is for
///
/// Successful live fetches are written to sqflite and to the shared cache, so
/// other users can fall back to them if an API is down.
class LivePriceRepository implements PriceRepository {
  LivePriceRepository({
    this.db,
    TruncgilApi? truncgil,
    CoinGeckoApi? coingecko,
    FrankfurterApi? frankfurter,
    TefasApi? tefas,
    StockApi? stocks,
    FirebaseFirestore? sharedCache,
  }) : _truncgil = truncgil ?? TruncgilApi(),
       _coingecko = coingecko ?? CoinGeckoApi(),
       _frankfurter = frankfurter ?? FrankfurterApi(),
       _tefas = tefas ?? TefasApi(),
       _stocks = stocks ?? StockApi(),
       _fs = sharedCache;

  final AppDatabase? db;
  final TruncgilApi _truncgil;
  final CoinGeckoApi _coingecko;
  // ignore: unused_field
  final FrankfurterApi _frankfurter; // used by syncHistory (TODO)
  final TefasApi _tefas;
  final StockApi _stocks;
  final FirebaseFirestore? _fs;

  /// Last known prices when there is no sqflite (memory backend).
  final _memory = <String, LatestPrice>{};

  Future<Map<String, LatestPrice>> _loadLatest() async =>
      db == null ? Map.of(_memory) : db!.loadLatest();

  Future<void> _saveLatest(
    Map<String, double> prices,
    DateTime at, {
    Map<String, DateTime> days = const {},
  }) async {
    if (db != null) return db!.saveLatest(prices, at, days: days);
    prices.forEach((id, p) => _memory[id] = (price: p, fetchedAt: at, day: days[id]));
  }

  /// The last known prices, with the day each fund and stock price is for.
  /// With sqflite they survive a restart, so the dashboard has values at
  /// once, also offline (US-2.10).
  @override
  Future<PriceSnapshot> loadCached() async {
    final rows = await _loadLatest();
    if (rows.isEmpty) return PriceSnapshot.empty;
    final asOf = rows.values.map((r) => r.fetchedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    return PriceSnapshot(
      prices: {for (final e in rows.entries) e.key: e.value.price},
      asOf: asOf,
      priceDays: {for (final e in rows.entries) e.key: ?e.value.day},
    );
  }

  @override
  Future<PriceSnapshot> refresh({Set<String> listed = const {}}) async {
    final now = DateTime.now();
    // All sources at once, so a slow one doesn't add to the others' wait.
    final (truncgil, coingecko, funds) = await (
      _fetchTruncgil(),
      _fetchCoinGecko(),
      _fetchListed(listed),
    ).wait;
    final live = {...truncgil, ...coingecko, for (final e in funds.entries) e.key: e.value.price};
    final days = {for (final e in funds.entries) e.key: e.value.day};

    if (live.isNotEmpty) {
      await _saveLatest(live, now, days: days);
      // Not awaited: offline, Firestore only resolves once it is back online.
      unawaited(_writeSharedCache(live, now));
    }

    final missing = {
      ...instruments.where((i) => i.source != PriceSource.fixed).map((i) => i.id),
      ...listed,
    }.difference(live.keys.toSet());
    if (missing.isEmpty) return PriceSnapshot(prices: live, asOf: now, priceDays: days);

    // Fallbacks for whatever the APIs didn't return.
    final shared = await _readSharedCache();
    final cached = await _loadLatest();
    final prices = {...live};
    final lastKnownAt = <String, DateTime>{};
    for (final id in missing) {
      if (shared != null && shared.prices.containsKey(id)) {
        prices[id] = shared.prices[id]!;
        lastKnownAt[id] = shared.updatedAt;
      } else if (cached.containsKey(id)) {
        prices[id] = cached[id]!.price;
        lastKnownAt[id] = cached[id]!.fetchedAt;
        if (cached[id]!.day case final day?) days[id] = day;
      }
    }
    return PriceSnapshot(
      prices: prices,
      asOf: live.isEmpty ? (lastKnownAt.values.fold<DateTime?>(null, _latest) ?? now) : now,
      failed: missing,
      lastKnownAt: lastKnownAt,
      priceDays: days,
    );
  }

  /// Funds (TEFAS) and stocks (İş Yatırım) by instrument id.
  @override
  Future<Map<String, ListedPrice>> fetchListed(Set<String> ids) async {
    final got = await _fetchListed(ids);
    if (got.isNotEmpty) {
      await _saveLatest(
        {for (final e in got.entries) e.key: e.value.price},
        DateTime.now(),
        days: {for (final e in got.entries) e.key: e.value.day},
      );
    }
    return got;
  }

  /// Each fund from TEFAS and stock from İş Yatırım, all at once; ones that fail or don't exist are
  /// left out.
  Future<Map<String, ListedPrice>> _fetchListed(Set<String> ids) async {
    final answers = await Future.wait([
      for (final id in ids) _fetchOne(instrumentById(id)).then((p) => (id, p)),
    ]);
    return {for (final (id, p) in answers) id: ?p};
  }

  Future<ListedPrice?> _fetchOne(Instrument i) async {
    try {
      return switch (i.source) {
        PriceSource.tefas => await _tefas.fetchLatest(i.sourceKey!),
        PriceSource.isyatirim => await _stocks.fetchLatest(i.sourceKey!),
        _ => null,
      };
    } catch (_) {
      return null; // fall back to the caches
    }
  }

  /// Gold and FX by instrument id; empty if Truncgil fails.
  Future<Map<String, double>> _fetchTruncgil() async {
    try {
      final t = await _truncgil.fetchToday();
      return {
        for (final i in instruments.where((i) => i.source == PriceSource.truncgil))
          i.id: ?t.prices[i.sourceKey],
      };
    } catch (_) {
      return const {}; // fall back to the caches
    }
  }

  /// Crypto by instrument id; empty if CoinGecko fails.
  Future<Map<String, double>> _fetchCoinGecko() async {
    try {
      final crypto = instruments.where((i) => i.source == PriceSource.coingecko);
      final c = await _coingecko.fetchPrices(crypto.map((i) => i.sourceKey!));
      return {for (final i in crypto) i.id: ?c[i.sourceKey]};
    } catch (_) {
      return const {}; // fall back to the caches
    }
  }

  @override
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async => PriceHistory(
    instrumentId,
    db == null
        ? const {}
        : await db!.loadHistory(instrumentId, fromDay: from == null ? null : isoDay(from)),
  );

  /// TODO(US-5.2): backfill daily history into sqflite for the charts.
  /// - crypto: CoinGecko market_chart (365 days)
  /// - USD/EUR/GBP: Frankfurter time series
  /// - gold: CoinGecko `pax-gold` (₺ per troy oz) / 31.1035, rescaled so the
  ///   last day equals Truncgil's gram price; coins = gram history × (coin
  ///   price / gram price) today
  /// Also append today's live price on every successful refresh.
  @override
  Future<void> syncHistory() async {}

  Future<void> _writeSharedCache(Map<String, double> prices, DateTime at) async {
    if (_fs == null) return;
    try {
      await _fs.doc('prices/${isoDay(at)}').set({
        'prices': prices,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      /* shared cache is best-effort */
    }
  }

  Future<({Map<String, double> prices, DateTime updatedAt})?> _readSharedCache() async {
    if (_fs == null) return null;
    try {
      final snap = await _fs
          .doc('prices/${isoDay(DateTime.now())}')
          .get()
          .timeout(_sharedCacheTimeout);
      final data = snap.data();
      if (data == null) return null;
      return (
        prices: (data['prices'] as Map).map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Offline, a Firestore read can wait for the server; the caller has the
  /// local last-known prices to fall back on.
  static const _sharedCacheTimeout = Duration(seconds: 5);

  static DateTime? _latest(DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a;
}
