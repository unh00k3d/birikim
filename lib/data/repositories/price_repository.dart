import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';
import '../local/app_database.dart';
import '../remote/coingecko_api.dart';
import '../remote/frankfurter_api.dart';
import '../remote/truncgil_api.dart';

/// Live prices with offline fallback. Order of preference per instrument:
/// 1. live API (Truncgil / CoinGecko)
/// 2. today's shared Firestore cache `prices/{YYYY-MM-DD}`
/// 3. last known price in sqflite
///
/// Successful live fetches are written to sqflite and to the shared cache, so
/// other users can fall back to them if an API is down.
class PriceRepository {
  PriceRepository({
    required this.db,
    TruncgilApi? truncgil,
    CoinGeckoApi? coingecko,
    FrankfurterApi? frankfurter,
    FirebaseFirestore? firestore,
  })  : _truncgil = truncgil ?? TruncgilApi(),
        _coingecko = coingecko ?? CoinGeckoApi(),
        _frankfurter = frankfurter ?? FrankfurterApi(),
        _fs = firestore ?? FirebaseFirestore.instance;

  final AppDatabase db;
  final TruncgilApi _truncgil;
  final CoinGeckoApi _coingecko;
  // ignore: unused_field
  final FrankfurterApi _frankfurter; // used by syncHistory (TODO)
  final FirebaseFirestore _fs;

  /// Last known prices from sqflite — shown instantly on app start.
  Future<PriceSnapshot> loadCached() async {
    final rows = await db.loadLatest();
    if (rows.isEmpty) return PriceSnapshot.empty;
    final asOf = rows.values.map((r) => r.fetchedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    return PriceSnapshot(prices: {for (final e in rows.entries) e.key: e.value.price}, asOf: asOf);
  }

  /// Fetches every instrument's live price. Never throws: instruments that
  /// could not be fetched keep their last known price and are listed in
  /// [PriceSnapshot.failed].
  Future<PriceSnapshot> refresh() async {
    final now = DateTime.now();
    final live = <String, double>{};

    try {
      final t = await _truncgil.fetchToday();
      for (final i in instruments.where((i) => i.source == PriceSource.truncgil)) {
        final p = t.prices[i.sourceKey];
        if (p != null) live[i.id] = p;
      }
    } catch (_) {/* fall back below */}

    try {
      final crypto = instruments.where((i) => i.source == PriceSource.coingecko);
      final c = await _coingecko.fetchPrices(crypto.map((i) => i.sourceKey!));
      for (final i in crypto) {
        final p = c[i.sourceKey];
        if (p != null) live[i.id] = p;
      }
    } catch (_) {/* fall back below */}

    if (live.isNotEmpty) {
      await db.saveLatest(live, now);
      await _writeSharedCache(live, now);
    }

    final missing = instruments
        .where((i) => i.source != PriceSource.fixed && !live.containsKey(i.id))
        .map((i) => i.id)
        .toSet();
    if (missing.isEmpty) return PriceSnapshot(prices: live, asOf: now);

    // Fallbacks for whatever the APIs didn't return.
    final shared = await _readSharedCache();
    final cached = await db.loadLatest();
    final prices = {...live};
    final lastKnownAt = <String, DateTime>{};
    for (final id in missing) {
      if (shared != null && shared.prices.containsKey(id)) {
        prices[id] = shared.prices[id]!;
        lastKnownAt[id] = shared.updatedAt;
      } else if (cached.containsKey(id)) {
        prices[id] = cached[id]!.price;
        lastKnownAt[id] = cached[id]!.fetchedAt;
      }
    }
    return PriceSnapshot(
      prices: prices,
      asOf: live.isEmpty ? (lastKnownAt.values.fold<DateTime?>(null, _latest) ?? now) : now,
      failed: missing,
      lastKnownAt: lastKnownAt,
    );
  }

  /// Daily ₺ history for one instrument from sqflite.
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async =>
      PriceHistory(
        instrumentId,
        await db.loadHistory(instrumentId, fromDay: from == null ? null : isoDay(from)),
      );

  /// TODO(US-5.2): backfill daily history into sqflite for the charts.
  /// - crypto: CoinGecko market_chart (365 days)
  /// - USD/EUR/GBP: Frankfurter time series
  /// - gold: CoinGecko `pax-gold` (₺ per troy oz) / 31.1035, rescaled so the
  ///   last day equals Truncgil's gram price; coins = gram history × (coin
  ///   price / gram price) today
  /// Also append today's live price on every successful refresh.
  Future<void> syncHistory() async {}

  Future<void> _writeSharedCache(Map<String, double> prices, DateTime at) async {
    try {
      await _fs.doc('prices/${isoDay(at)}').set({
        'prices': prices,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {/* shared cache is best-effort */}
  }

  Future<({Map<String, double> prices, DateTime updatedAt})?> _readSharedCache() async {
    try {
      final snap = await _fs.doc('prices/${isoDay(DateTime.now())}').get();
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

  static DateTime? _latest(DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a;
}
