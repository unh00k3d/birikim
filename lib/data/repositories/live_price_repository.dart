import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/asset_type.dart';
import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';
import '../local/app_database.dart';
import '../remote/coingecko_api.dart';
import '../remote/frankfurter_api.dart';
import '../remote/stock_api.dart';
import '../remote/tefas_api.dart';
import '../remote/truncgil_api.dart';
import '../remote/yahoo_crypto_api.dart';
import 'price_repository.dart';
import 'shared_price_cache.dart';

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
    YahooCryptoApi? yahoo,
    FrankfurterApi? frankfurter,
    TefasApi? tefas,
    StockApi? stocks,
    FirebaseFirestore? sharedCache,
    DateTime Function()? now,
    this.historyPause = const Duration(seconds: 6),
  }) : _now = now ?? DateTime.now,
       _truncgil = truncgil ?? TruncgilApi(),
       _coingecko = coingecko ?? CoinGeckoApi(),
       _yahoo = yahoo ?? YahooCryptoApi(),
       _frankfurter = frankfurter ?? FrankfurterApi(),
       _tefas = tefas ?? TefasApi(),
       _stocks = stocks ?? StockApi(),
       _shared = sharedCache == null ? null : SharedPriceCache(sharedCache);

  final AppDatabase? db;
  final TruncgilApi _truncgil;
  final CoinGeckoApi _coingecko;
  final YahooCryptoApi _yahoo;
  final FrankfurterApi _frankfurter;
  final TefasApi _tefas;
  final StockApi _stocks;
  final SharedPriceCache? _shared;
  final DateTime Function() _now;

  /// Wait between CoinGecko history calls: its free tier allows only a few
  /// calls a minute, and the live refresh needs one too.
  final Duration historyPause;

  /// Days of history kept for the charts (CoinGecko's free-tier limit).
  static const historyDays = 365;

  /// A history this many days short of [historyDays] still counts as
  /// complete (e.g. the year began on a weekend without an ECB rate).
  static const _coverageSlack = Duration(days: 7);

  /// CoinGecko id of PAX Gold: one token is one troy ounce of gold.
  static const paxGoldId = 'pax-gold';
  static const troyOunceGrams = 31.1035;

  /// Silver: PAX Gold says nothing about it, so it has no history.
  static const silverId = 'gumus';

  /// Months of fund and stock history kept: TEFAS's longest period, so
  /// past-dated purchases of the last five years get a price.
  static const listedHistoryMonths = 60;

  /// The day [syncHistory] last ran for crypto and FX, for gold and for
  /// each fund and stock, and the runs in progress. Gold waits for today's
  /// live gram price, so it counts as done only once it had one.
  String? _historySyncedOn;
  String? _goldSyncedOn;
  final _listedSyncedOn = <String, String>{};
  Future<void>? _historySync;
  final _listedSyncs = <String, Future<void>>{};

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
    final now = _now();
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
      await _appendHistory(live, now, listed: days.keys.toSet());
      // Not awaited: offline, Firestore only resolves once it is back online.
      unawaited(_writeSharedCache(live, now, days));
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
        if (shared.days[id] case final day?) days[id] = day;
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
        _now(),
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

  /// Crypto by instrument id from CoinGecko, with Yahoo for any it misses;
  /// empty if both fail.
  Future<Map<String, double>> _fetchCoinGecko() async {
    final crypto = instruments.where((i) => i.source == PriceSource.coingecko).toList();
    final got = <String, double>{};
    try {
      final c = await _coingecko.fetchPrices(crypto.map((i) => i.sourceKey!));
      got.addAll({for (final i in crypto) i.id: ?c[i.sourceKey]});
    } catch (_) {
      // Some mobile networks reset connections to crypto sites: try Yahoo.
    }
    final missing = crypto.where((i) => !got.containsKey(i.id)).map((i) => i.id);
    if (missing.isEmpty) return got;
    try {
      got.addAll(await _yahoo.fetchPrices(missing));
    } catch (_) {
      // fall back to the caches
    }
    return got;
  }

  @override
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async => PriceHistory(
    instrumentId,
    db == null
        ? const {}
        : await db!.loadHistory(instrumentId, fromDay: from == null ? null : isoDay(from)),
  );

  /// How far back [priceOn] looks for a stored day: a weekend or holiday
  /// is a few days, a longer gap would give a misleading price.
  static const priceOnLookback = Duration(days: 7);

  @override
  Future<DayPrice?> priceOn(String instrumentId, DateTime day) async {
    final db = this.db;
    if (db == null) return null;
    try {
      final row = await db.priceOnOrBefore(
        instrumentId,
        isoDay(day),
        notBefore: isoDay(dayOnly(day).subtract(priceOnLookback)),
      );
      return row == null ? null : (price: row.price, day: parseDay(row.day));
    } catch (_) {
      return null; // the user types the price
    }
  }

  /// Downloads the daily history the charts need (US-7.2) into sqflite, in
  /// the background: at most once a day per instrument, and incremental —
  /// an instrument with every day up to yesterday stored makes no request.
  /// Sources:
  /// - crypto: CoinGecko market_chart (up to 365 days)
  /// - USD/EUR/GBP: Frankfurter (ECB, business days; weekends and holidays
  ///   carry the previous rate forward)
  /// - gold: CoinGecko `pax-gold` (₺ per troy oz) / 31.1035, rescaled so
  ///   today equals Truncgil's gram price; coins and bilezik = gram history ×
  ///   (their price / gram price) today. Silver has no history source.
  /// - the funds and stocks in [listed] (US-7.7): TEFAS and İş Yatırım,
  ///   [listedHistoryMonths] back, publication / trading days only
  /// Today's row comes from the live price ([refresh]), so a download never
  /// writes today or overwrites a day already stored. A source that fails
  /// leaves its instruments' history as it was; a day it has no point for
  /// takes the previous day's. Gold waits for today's gram price: a call
  /// before it arrived leaves gold to the next call. A fund or stock added
  /// after today's run is downloaded by the next call. Never throws.
  @override
  Future<void> syncHistory({Set<String> listed = const {}, bool catalogue = true}) {
    final db = this.db;
    if (db == null) return Future.value();
    final today = isoDay(_now());
    final ids = {
      for (final id in listed)
        if (isListedId(id) && _listedSyncedOn[id] != today) id,
    };
    // Funds and stocks run on their own, not after CoinGecko's slow paced
    // calls: one picked on S4 while the catalogue syncs starts at once.
    final start = ids.difference(_listedSyncs.keys.toSet());
    if (start.isNotEmpty) {
      final run = _syncListed(db, start, parseDay(today))
          .catchError((Object _) {}) // e.g. a database error: try again tomorrow
          .whenComplete(() {
            for (final id in start) {
              _listedSyncedOn[id] = today;
              _listedSyncs.remove(id);
            }
          });
      for (final id in start) {
        _listedSyncs[id] = run;
      }
    }
    return Future.wait([
      if (catalogue) _syncCatalogue(db, today),
      for (final id in ids) ?_listedSyncs[id],
    ]).then((_) {});
  }

  /// Crypto, FX and gold: one run at a time, at most once a day (gold
  /// until it had today's gram price).
  Future<void> _syncCatalogue(AppDatabase db, String today) {
    if (_historySync case final running?) return running;
    final cryptoAndFx = _historySyncedOn != today;
    if (!cryptoAndFx && _goldSyncedOn == today) return Future.value();
    return _historySync = _syncHistory(db, parseDay(today), cryptoAndFx: cryptoAndFx)
        .catchError((Object _) {}) // e.g. a database error: try again tomorrow
        .whenComplete(() {
          _historySyncedOn = today;
          _historySync = null;
        });
  }

  /// Funds and stocks, one after the other; one that fails keeps what it
  /// had and the others go on.
  Future<void> _syncListed(AppDatabase db, Set<String> ids, DateTime today) async {
    final latest = ids.isEmpty ? const <String, LatestPrice>{} : await db.loadLatest();
    for (final id in ids) {
      final i = instrumentById(id);
      try {
        final from = await _listedFrom(db, id, today, latest[id]);
        if (from == null) continue;
        switch (i.source) {
          case PriceSource.tefas:
            await _syncFund(db, i, from, today);
          case PriceSource.isyatirim:
            await _syncStock(db, i, from, today);
          default:
        }
      } catch (_) {
        // try again tomorrow; stored days stay as they are
      }
    }
  }

  /// The first day to download for fund or stock [id], or null when
  /// nothing newer can exist. Their history only has publication / trading
  /// days and comes only from downloads, so it continues after the last
  /// stored day; with none stored, it goes [listedHistoryMonths] back.
  /// Nothing is missing once the last stored day reaches yesterday, or the
  /// day of today's latest price (e.g. Friday's close on a Monday).
  Future<DateTime?> _listedFrom(
    AppDatabase db,
    String id,
    DateTime today,
    LatestPrice? latest,
  ) async {
    final range = await db.historyRange(id, before: isoDay(today));
    if (range == null) {
      return DateTime.utc(today.year, today.month - listedHistoryMonths, today.day);
    }
    final from = parseDay(range.last).add(const Duration(days: 1));
    var newest = today.subtract(const Duration(days: 1));
    if (latest?.day case final day?
        when isoDay(latest!.fetchedAt) == isoDay(_now()) && day.isBefore(newest)) {
      newest = day;
    }
    return from.isAfter(newest) ? null : from;
  }

  /// One TEFAS request with the shortest period that reaches back to [from].
  Future<void> _syncFund(AppDatabase db, Instrument fund, DateTime from, DateTime today) async {
    final months = TefasApi.periods.firstWhere(
      (m) => !DateTime.utc(today.year, today.month - m, today.day).isAfter(from),
      orElse: () => TefasApi.periods.last,
    );
    final rows = await _tefas.fetchHistory(fund.sourceKey!, months: months);
    await db.saveHistory(fund.id, _listedBetween(rows, from, today), replace: false);
  }

  /// İş Yatırım in chunks of at most [StockApi.maxChunk], oldest first,
  /// each saved before the next: a failure stops there and the next run
  /// continues after the last stored day.
  Future<void> _syncStock(AppDatabase db, Instrument stock, DateTime from, DateTime today) async {
    final yesterday = today.subtract(const Duration(days: 1));
    for (var start = from; !start.isAfter(yesterday);) {
      var end = start.add(StockApi.maxChunk - const Duration(days: 1));
      if (end.isAfter(yesterday)) end = yesterday;
      final rows = await _stocks.fetchHistory(stock.sourceKey!, start, end);
      await db.saveHistory(stock.id, _listedBetween(rows, start, today), replace: false);
      start = end.add(const Duration(days: 1));
    }
  }

  /// [rows] by `YYYY-MM-DD`, from [from] up to, not including, [today].
  static Map<String, double> _listedBetween(
    Map<DateTime, double> rows,
    DateTime from,
    DateTime today,
  ) => _between({for (final e in rows.entries) isoDay(e.key): e.value}, from, today);

  Future<void> _syncHistory(AppDatabase db, DateTime today, {required bool cryptoAndFx}) async {
    // CoinGecko's free tier allows only a few calls a minute; a gold-only
    // run comes right after the live refresh's call, so it waits too.
    var calls = cryptoAndFx ? 0 : 1;
    Future<T> coingecko<T>(Future<T> Function() call) async {
      if (calls++ > 0) await Future<void>.delayed(historyPause);
      return call();
    }

    for (final i in instruments.where((i) => cryptoAndFx && i.source == PriceSource.coingecko)) {
      final from = await _historyFrom(db, i.id, today);
      if (from == null) continue;
      try {
        final byDay = await coingecko(
          () => _coingecko.fetchDailyHistory(i.sourceKey!, days: _chartDays(from, today)),
        );
        await db.saveHistory(i.id, _carryForward(byDay, from, today), replace: false);
      } catch (_) {
        // try again tomorrow; stored days stay as they are
      }
    }

    for (final id in cryptoAndFx ? const ['USD', 'EUR', 'GBP'] : const <String>[]) {
      final from = await _historyFrom(db, id, today);
      if (from == null) continue;
      try {
        final yesterday = today.subtract(const Duration(days: 1));
        // A week earlier, so a range starting on a holiday has a rate to carry.
        final rates = await _frankfurter.fetchDailyHistory(
          id,
          from.subtract(const Duration(days: 7)),
          yesterday,
        );
        await db.saveHistory(id, _carryForward(rates, from, today), replace: false);
      } catch (_) {}
    }

    try {
      await _syncGold(db, today, (call) => coingecko(call));
    } catch (_) {}
  }

  /// Gram gold from PAX Gold, rescaled to Truncgil's gram price today; the
  /// other gold instruments follow the stored gram history by today's
  /// price ratio, each over its own missing days, so one missing from an
  /// earlier feed still gets its year. Needs today's live gram price;
  /// without it, gold is left to the next call.
  Future<void> _syncGold(
    AppDatabase db,
    DateTime today,
    Future<Map<String, double>> Function(Future<Map<String, double>> Function()) coingecko,
  ) async {
    final latest = await db.loadLatest();
    bool fresh(String id) => latest[id] != null && isoDay(latest[id]!.fetchedAt) == isoDay(_now());
    if (!fresh(gramGoldId)) return;
    _goldSyncedOn = isoDay(today);
    final gramToday = latest[gramGoldId]!.price;
    final from = await _historyFrom(db, gramGoldId, today);
    if (from != null) {
      try {
        final pax = await coingecko(
          () => _coingecko.fetchDailyHistory(paxGoldId, days: _chartDays(from, today)),
        );
        if (pax.isNotEmpty) {
          // The last point is CoinGecko's current price, i.e. today.
          final paxNow = pax[pax.keys.reduce((a, b) => a.compareTo(b) > 0 ? a : b)]!;
          final scale = gramToday / (paxNow / troyOunceGrams);
          await db.saveHistory(gramGoldId, {
            for (final e in _carryForward(pax, from, today).entries)
              e.key: e.value / troyOunceGrams * scale,
          }, replace: false);
        }
      } catch (_) {
        // try again tomorrow; the coins still follow the stored gram days
      }
    }
    Map<String, double>? gram;
    for (final i in instruments) {
      if (i.type != AssetType.gold || i.id == gramGoldId || i.id == silverId) continue;
      if (!fresh(i.id)) continue;
      final coinFrom = await _historyFrom(db, i.id, today);
      if (coinFrom == null) continue;
      gram ??= await db.loadHistory(gramGoldId);
      final ratio = latest[i.id]!.price / gramToday;
      await db.saveHistory(i.id, {
        for (final e in _between(gram, coinFrom, today).entries) e.key: e.value * ratio,
      }, replace: false);
    }
  }

  /// The first day to download for [id], or null when its history has
  /// every day up to yesterday. History that doesn't go back about a year
  /// (e.g. only the live prices of the last few days) gets the whole year;
  /// otherwise the download starts at the first missing day, so a day the
  /// live price was stored but the download failed leaves no hole behind it.
  Future<DateTime?> _historyFrom(AppDatabase db, String id, DateTime today) async {
    final range = await db.historyRange(id, before: isoDay(today));
    final yearAgo = today.subtract(const Duration(days: historyDays));
    if (range == null || parseDay(range.first).isAfter(yearAgo.add(_coverageSlack))) return yearAgo;
    final stored = (await db.loadHistory(id, fromDay: range.first)).keys.toSet();
    for (var d = parseDay(range.first); d.isBefore(today); d = d.add(const Duration(days: 1))) {
      if (!stored.contains(isoDay(d))) return d;
    }
    return null;
  }

  /// The days of [byDay] from [from] up to, not including, [today].
  static Map<String, double> _between(Map<String, double> byDay, DateTime from, DateTime today) {
    final (a, b) = (isoDay(from), isoDay(today));
    return {
      for (final e in byDay.entries)
        if (e.key.compareTo(a) >= 0 && e.key.compareTo(b) < 0) e.key: e.value,
    };
  }

  /// One rate per calendar day from [from] up to, not including, [today]:
  /// a day without an ECB rate (weekend, holiday) takes the previous one.
  static Map<String, double> _carryForward(
    Map<String, double> rates,
    DateTime from,
    DateTime today,
  ) {
    final days = rates.keys.toList()..sort();
    final out = <String, double>{};
    double? last;
    var next = 0;
    for (
      var d = parseDay(days.isEmpty ? isoDay(from) : days.first);
      d.isBefore(today);
      d = d.add(const Duration(days: 1))
    ) {
      final key = isoDay(d);
      while (next < days.length && days[next].compareTo(key) <= 0) {
        last = rates[days[next++]];
      }
      if (last != null && !d.isBefore(from)) out[key] = last;
    }
    return out;
  }

  /// CoinGecko's `days` for daily points from [from] on: one more than the
  /// days in between, since the window ends now, not at midnight.
  static int _chartDays(DateTime from, DateTime today) =>
      min(daysBetween(from, today) + 1, historyDays);

  Future<void> _writeSharedCache(
    Map<String, double> prices,
    DateTime at,
    Map<String, DateTime> days,
  ) async {
    try {
      await _shared?.write(prices, at, days: days);
    } catch (_) {
      /* shared cache is best-effort */
    }
  }

  /// Today's live prices as today's history row (charts need every day).
  /// Funds and stocks are left out: their price is for their own price day,
  /// and their history comes only from [syncHistory], which continues
  /// after the last stored day.
  Future<void> _appendHistory(
    Map<String, double> live,
    DateTime now, {
    required Set<String> listed,
  }) async {
    if (db == null) return;
    try {
      await db!.saveDay(isoDay(now), {
        for (final e in live.entries)
          if (!listed.contains(e.key)) e.key: e.value,
      });
    } catch (_) {
      // history is best-effort; the prices are already saved
    }
  }

  /// Offline, a Firestore read can wait for the server; the caller has the
  /// local last-known prices to fall back on, so it gives up after a while.
  Future<SharedPrices?> _readSharedCache() async {
    try {
      return await _shared?.read(_now());
    } catch (_) {
      return null;
    }
  }

  static DateTime? _latest(DateTime? a, DateTime b) => a == null || b.isAfter(a) ? b : a;
}
