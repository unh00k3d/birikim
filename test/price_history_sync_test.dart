// LivePriceRepository.syncHistory (US-7.2) against fake CoinGecko,
// Frankfurter and Truncgil servers and a temporary sqflite database: what
// is downloaded, how gold is derived, that it only fetches missing days and
// that failures leave stored history alone. No real network calls.
import 'dart:convert';

import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/remote/coingecko_api.dart';
import 'package:birikim/data/remote/frankfurter_api.dart';
import 'package:birikim/data/remote/http_retry.dart';
import 'package:birikim/data/remote/truncgil_api.dart';
import 'package:birikim/data/repositories/live_price_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'live_price_repository_test.dart' show coingeckoJson, truncgilJson;
import 'support/no_yahoo.dart';
import 'support/ffi_database.dart';

const fast = RetryPolicy(timeout: Duration(milliseconds: 200), backoff: Duration.zero);

/// PAX Gold in ₺ per troy ounce on [day] (UTC midnight): rises 10 ₺ a day.
double paxOn(DateTime day) => 200000.0 + 10 * day.difference(DateTime.utc(2025)).inDays;

/// PAX Gold's current price, CoinGecko's last chart point.
const paxNow = 210000.0;

/// A coin's price on [day]: distinct per coin and per day.
double coinOn(String id, DateTime day) =>
    id.length * 1000.0 + day.difference(DateTime.utc(2025)).inDays;

/// The ECB's ₺ rate of [currency] on [day] (business days only).
double fxOn(String currency, DateTime day) =>
    currency.codeUnitAt(0) + day.difference(DateTime.utc(2025)).inDays / 100;

class HistoryServer {
  HistoryServer(this.now);

  /// The fake clock; tests move it forward.
  DateTime now;

  bool chartsFail = false;
  bool frankfurterFails = false;
  bool truncgilFails = false;

  /// Truncgil keys left out of the feed (e.g. a cut-off last entry).
  final truncgilDrop = <String>{};

  /// Days (`YYYY-MM-DD`) the charts have no point for.
  final chartGaps = <String>{};
  final requests = <http.Request>[];

  Iterable<http.Request> get charts => requests.where((r) => r.url.path.endsWith('/market_chart'));
  Iterable<http.Request> get frankfurter =>
      requests.where((r) => r.url.host == 'api.frankfurter.dev');

  late final client = MockClient((req) async {
    requests.add(req);
    final path = req.url.path;
    if (req.url.host == 'finans.truncgil.com') {
      if (truncgilFails) return _status(500);
      return _json(truncgilJson()..removeWhere((k, _) => truncgilDrop.contains(k)));
    }
    if (req.url.host == 'api.frankfurter.dev') {
      if (frankfurterFails) return _status(503);
      return _json(_frankfurter(req.url));
    }
    if (path.endsWith('/simple/price')) return _json(coingeckoJson());
    if (path.endsWith('/market_chart')) {
      if (chartsFail) return _status(500);
      return _json(_chart(path.split('/')[4], int.parse(req.url.queryParameters['days']!)));
    }
    return _status(404);
  });

  /// Daily points at 00:00 UTC for the last [days] days, then "now".
  Map<String, Object?> _chart(String id, int days) {
    final today = DateTime.utc(now.year, now.month, now.day);
    double price(DateTime d) => id == 'pax-gold' ? paxOn(d) : coinOn(id, d);
    return {
      'prices': [
        for (var i = days - 1; i >= 0; i--)
          if (!chartGaps.contains(isoDay(today.subtract(Duration(days: i)))))
            [
              today.subtract(Duration(days: i)).millisecondsSinceEpoch,
              price(today.subtract(Duration(days: i))),
            ],
        [now.toUtc().millisecondsSinceEpoch, id == 'pax-gold' ? paxNow : price(today) + 0.5],
      ],
    };
  }

  /// `/v1/<from>..<to>?base=USD&symbols=TRY`, business days only.
  Map<String, Object?> _frankfurter(Uri url) {
    final [from, to] = url.pathSegments.last.split('..').map(parseDay).toList();
    final base = url.queryParameters['base']!;
    return {
      'base': base,
      'rates': {
        for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1)))
          if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday)
            isoDay(d): {'TRY': fxOn(base, d)},
      },
    };
  }

  static http.Response _json(Object json) => http.Response.bytes(
    utf8.encode(jsonEncode(json)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  static http.Response _status(int code) => http.Response('', code);

  LivePriceRepository repository(AppDatabase? db) => LivePriceRepository(
    db: db,
    truncgil: TruncgilApi(client: client, policy: fast),
    yahoo: noYahoo(),
    coingecko: CoinGeckoApi(client: client, policy: fast),
    frankfurter: FrankfurterApi(client: client, policy: fast),
    now: () => now,
    historyPause: Duration.zero,
  );
}

void main() {
  final factory = ffiFactory();
  late AppDatabase db;
  late HistoryServer server;

  // Monday 23 Nov 2026, afternoon.
  final monday = DateTime(2026, 11, 23, 15);

  setUp(() async {
    final path = dbPath(await tempDbDir(addTearDown));
    db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);
    server = HistoryServer(monday);
  });

  /// A refresh (today's live prices) followed by the history download.
  Future<LivePriceRepository> refreshAndSync() async {
    final repo = server.repository(db);
    await repo.refresh();
    await repo.syncHistory();
    return repo;
  }

  test('a refresh stores today\'s live prices as today\'s history', () async {
    final snap = await server.repository(db).refresh();
    expect(await db.loadHistory('gram'), {'2026-11-23': snap.prices['gram']});
    expect(await db.loadHistory('BTC'), {'2026-11-23': 4190673.0});
  });

  group('first sync', () {
    test('crypto: a year of daily closes, today stays the live price', () async {
      await refreshAndSync();
      final btc = await db.loadHistory('BTC');
      expect(btc.length, 365); // 364 downloaded days + today
      expect(btc.keys.first, '2025-11-24');
      expect(btc['2026-11-22'], coinOn('bitcoin', DateTime.utc(2026, 11, 22)));
      expect(btc['2026-11-23'], 4190673.0);
      final req = server.charts.firstWhere((r) => r.url.path.contains('/bitcoin/'));
      expect(req.url.queryParameters, {'vs_currency': 'try', 'days': '365', 'interval': 'daily'});
    });

    test('FX: a year from Frankfurter, weekends carry Friday forward', () async {
      await refreshAndSync();
      final usd = await db.loadHistory('USD');
      expect(usd.keys.first, '2025-11-23');
      expect(usd.length, 366); // every day of the year + today
      final friday = fxOn('USD', DateTime.utc(2026, 11, 20));
      expect(usd['2026-11-20'], friday);
      expect(usd['2026-11-21'], friday);
      expect(usd['2026-11-22'], friday);
      // 23 Nov 2025 was a Sunday: the rate of Friday 21 Nov, a week earlier.
      expect(usd['2025-11-23'], fxOn('USD', DateTime.utc(2025, 11, 21)));
      final req = server.frankfurter.firstWhere((r) => r.url.queryParameters['base'] == 'USD');
      expect(req.url.pathSegments.last, '2025-11-16..2026-11-22');
      expect(req.url.queryParameters['symbols'], 'TRY');
      expect(await db.loadHistory('EUR'), hasLength(366));
      expect(await db.loadHistory('GBP'), hasLength(366));
    });

    test('gold: PAX Gold per gram, scaled to today\'s gram price; coins follow', () async {
      final repo = server.repository(db);
      final live = await repo.refresh();
      await repo.syncHistory();
      final gramLive = live.prices['gram']!;
      final gram = await db.loadHistory('gram');
      expect(gram.length, 365);
      // Scaled so that PAX Gold's price now equals Truncgil's gram price.
      final day = DateTime.utc(2026, 11, 22);
      expect(gram['2026-11-22'], closeTo(gramLive * paxOn(day) / paxNow, 1e-6));
      expect(gram['2026-11-23'], gramLive);
      final ceyrek = await db.loadHistory('ceyrek');
      final ratio = live.prices['ceyrek']! / gramLive;
      expect(ceyrek['2026-11-22'], closeTo(gram['2026-11-22']! * ratio, 1e-6));
      expect(await db.loadHistory('bilezik'), hasLength(365));
      // Silver can't be derived from gold: only its live price.
      expect(await db.loadHistory('gumus'), {'2026-11-23': live.prices['gumus']});
    });
  });

  test('a second sync on the same day makes no request', () async {
    final repo = await refreshAndSync();
    final before = server.requests.length;
    await repo.syncHistory();
    expect(server.requests.length, before);
  });

  test('after a restart the same day, up-to-date history is not fetched again', () async {
    await refreshAndSync();
    final before = server.requests.length;
    await server.repository(db).syncHistory(); // new run, nothing missing
    expect(server.requests.length, before);
  });

  test('days later only the missing days are fetched', () async {
    await refreshAndSync();
    final btcBefore = await db.loadHistory('BTC');

    server
      ..now =
          DateTime(2026, 11, 26, 10) // Thursday
      ..requests.clear();
    await refreshAndSync();

    final chart = server.charts.firstWhere((r) => r.url.path.contains('/bitcoin/'));
    expect(chart.url.queryParameters['days'], '3');
    final fx = server.frankfurter.firstWhere((r) => r.url.queryParameters['base'] == 'USD');
    expect(fx.url.pathSegments.last, '2026-11-17..2026-11-25');

    final btc = await db.loadHistory('BTC');
    expect(btc['2026-11-23'], btcBefore['2026-11-23']); // Monday's live price kept
    expect(btc['2026-11-24'], coinOn('bitcoin', DateTime.utc(2026, 11, 24)));
    expect(btc['2026-11-25'], coinOn('bitcoin', DateTime.utc(2026, 11, 25)));
    expect(btc['2026-11-26'], 4190673.0);
    expect(btc.length, btcBefore.length + 3);
    final usd = await db.loadHistory('USD');
    expect(usd['2026-11-25'], fxOn('USD', DateTime.utc(2026, 11, 25)));
    expect((await db.loadHistory('gram')).keys, containsAll(['2026-11-24', '2026-11-25']));
  });

  test('live prices alone don\'t count as history: the year is still fetched', () async {
    // A day with the history download failing leaves only the live row.
    server.chartsFail = true;
    server.frankfurterFails = true;
    await refreshAndSync();
    expect(await db.loadHistory('BTC'), hasLength(1));

    server
      ..now = DateTime(2026, 11, 24, 10)
      ..chartsFail = false
      ..frankfurterFails = false;
    await refreshAndSync();
    final btc = await db.loadHistory('BTC');
    expect(btc.length, greaterThan(360));
    expect(btc['2026-11-23'], 4190673.0); // yesterday's live row kept
  });

  test('a day stored only from the live price leaves no hole behind it', () async {
    await refreshAndSync(); // Monday: the whole year

    // Thursday, Tuesday and Wednesday missed: live prices arrive, the
    // history downloads fail.
    server
      ..now = DateTime(2026, 11, 26, 10)
      ..chartsFail = true
      ..frankfurterFails = true;
    final thursday = await (await refreshAndSync()).history('gram');
    expect(thursday.byDay['2026-11-24'], isNull);

    // Friday: the downloads work again and fill Tuesday and Wednesday.
    server
      ..now = DateTime(2026, 11, 27, 10)
      ..chartsFail = false
      ..frankfurterFails = false
      ..requests.clear();
    await refreshAndSync();
    final chart = server.charts.firstWhere((r) => r.url.path.contains('/bitcoin/'));
    expect(chart.url.queryParameters['days'], '4');
    final btc = await db.loadHistory('BTC');
    expect(btc['2026-11-24'], coinOn('bitcoin', DateTime.utc(2026, 11, 24)));
    expect(btc['2026-11-25'], coinOn('bitcoin', DateTime.utc(2026, 11, 25)));
    expect(btc['2026-11-26'], 4190673.0); // Thursday's live price kept
    final gram = await db.loadHistory('gram');
    expect(gram.keys, containsAll(['2026-11-24', '2026-11-25']));
    expect(gram['2026-11-26'], thursday.byDay['2026-11-26']);
    final usd = await db.loadHistory('USD');
    expect(usd['2026-11-25'], fxOn('USD', DateTime.utc(2026, 11, 25)));
  });

  test('a failing source leaves its history alone; the others still store', () async {
    await refreshAndSync();
    final btc = await db.loadHistory('BTC');
    final gram = await db.loadHistory('gram');

    server
      ..now = DateTime(2026, 11, 26, 10)
      ..chartsFail = true;
    await refreshAndSync();

    final btcAfter = await db.loadHistory('BTC');
    expect(btcAfter.length, btc.length + 1); // only Thursday's live price
    expect(btcAfter['2026-11-24'], isNull);
    expect({...btcAfter}..remove('2026-11-26'), btc);
    expect({...await db.loadHistory('gram')}..remove('2026-11-26'), gram);
    // Frankfurter was up.
    expect((await db.loadHistory('USD'))['2026-11-25'], fxOn('USD', DateTime.utc(2026, 11, 25)));
  });

  test('a malformed answer is a failure, not a crash', () async {
    final repo = server.repository(db);
    await repo.refresh();
    final bad = HistoryServer(monday);
    final broken = LivePriceRepository(
      db: db,
      yahoo: noYahoo(),
      coingecko: CoinGeckoApi(
        client: MockClient((_) async => http.Response('{"prices": "nope"}', 200)),
        policy: fast,
      ),
      frankfurter: FrankfurterApi(
        client: MockClient((_) async => http.Response('<html></html>', 200)),
        policy: fast,
      ),
      truncgil: TruncgilApi(client: bad.client, policy: fast),
      now: () => monday,
      historyPause: Duration.zero,
    );
    await broken.syncHistory();
    expect(await db.loadHistory('BTC'), {'2026-11-23': 4190673.0});
    expect(await db.loadHistory('USD'), hasLength(1));
  });

  test('without today\'s gram price gold history waits', () async {
    server.truncgilFails = true;
    await refreshAndSync();
    expect(server.charts.where((r) => r.url.path.contains('/pax-gold/')), isEmpty);
    expect(await db.loadHistory('gram'), isEmpty);
    expect(await db.loadHistory('BTC'), hasLength(365)); // crypto unaffected
  });

  test('gold waits for the gram price and comes later the same day', () async {
    server.truncgilFails = true;
    final repo = server.repository(db);
    await repo.refresh();
    await repo.syncHistory();
    expect(await db.loadHistory('gram'), isEmpty);

    // A pull to refresh a minute later gets Truncgil's prices.
    server
      ..truncgilFails = false
      ..requests.clear();
    await repo.refresh();
    await repo.syncHistory();
    expect(await db.loadHistory('gram'), hasLength(365));
    expect(await db.loadHistory('ceyrek'), hasLength(365));
    expect(server.charts.where((r) => r.url.path.contains('/pax-gold/')), hasLength(1));
    // Crypto and FX were done on the first run.
    expect(server.charts.where((r) => r.url.path.contains('/bitcoin/')), isEmpty);
    expect(server.frankfurter, isEmpty);

    server.requests.clear();
    await repo.syncHistory();
    expect(server.requests, isEmpty);
  });

  test('a coin missing from the first feed gets its year once it is back', () async {
    server.truncgilDrop.add('CUMHURIYETALTINI');
    await refreshAndSync();
    expect(await db.loadHistory('gram'), hasLength(365));
    expect(await db.loadHistory('cumhuriyet'), isEmpty);

    server
      ..now = DateTime(2026, 11, 24, 10)
      ..truncgilDrop.clear()
      ..requests.clear();
    final repo = server.repository(db);
    final live = await repo.refresh();
    await repo.syncHistory();

    // Gram had nothing missing, so no PAX Gold request: the coin follows
    // the stored gram days.
    expect(server.charts.where((r) => r.url.path.contains('/pax-gold/')), isEmpty);
    final gram = await db.loadHistory('gram');
    final coin = await db.loadHistory('cumhuriyet');
    expect(coin.length, 366); // a year up to yesterday + today
    expect(coin.keys.first, '2025-11-24');
    final ratio = live.prices['cumhuriyet']! / live.prices['gram']!;
    expect(coin['2026-03-10'], closeTo(gram['2026-03-10']! * ratio, 1e-6));
    expect(coin['2026-11-24'], live.prices['cumhuriyet']);
  });

  test('a day the source has no point for takes the previous day\'s, once', () async {
    server.chartGaps.add('2026-03-15');
    await refreshAndSync();
    final btc = await db.loadHistory('BTC');
    expect(btc['2026-03-15'], btc['2026-03-14']);
    final gram = await db.loadHistory('gram');
    expect(gram['2026-03-15'], gram['2026-03-14']);

    // The next day asks only for the new day, not again from March.
    server
      ..now = DateTime(2026, 11, 25, 10)
      ..requests.clear();
    await refreshAndSync();
    final chart = server.charts.firstWhere((r) => r.url.path.contains('/bitcoin/'));
    expect(chart.url.queryParameters['days'], '2');
    final pax = server.charts.firstWhere((r) => r.url.path.contains('/pax-gold/'));
    expect(pax.url.queryParameters['days'], '2');
  });

  test('without a database there is no history and no request', () async {
    final repo = server.repository(null);
    await repo.syncHistory();
    expect(server.requests, isEmpty);
    expect((await repo.history('BTC')).byDay, isEmpty);
  });

  test('history() reads what was stored, from a given day', () async {
    final repo = await refreshAndSync();
    final h = await repo.history('BTC', from: DateTime(2026, 11, 21));
    expect(h.byDay.keys, ['2026-11-21', '2026-11-22', '2026-11-23']);
  });
}
