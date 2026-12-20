// LivePriceRepository against a fake HTTP client (US-7.4): what reaches
// the dashboard when Truncgil and CoinGecko answer, fail, hang or return
// something unexpected. No real network calls.
import 'dart:async';
import 'dart:convert';

import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/remote/coingecko_api.dart';
import 'package:birikim/data/remote/http_retry.dart';
import 'package:birikim/data/remote/stock_api.dart';
import 'package:birikim/data/remote/tefas_api.dart';
import 'package:birikim/data/remote/truncgil_api.dart';
import 'package:birikim/data/remote/yahoo_crypto_api.dart';
import 'package:birikim/data/repositories/live_price_repository.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/ffi_database.dart';

const fast = RetryPolicy(timeout: Duration(milliseconds: 50), backoff: Duration.zero);

/// Every priced instrument in the catalogue.
final priced = {
  for (final i in instruments)
    if (i.source != PriceSource.fixed) i.id,
};
final gold = {
  for (final i in instruments)
    if (i.source == PriceSource.truncgil) i.id,
};
final crypto = priced.difference(gold);

/// Truncgil's today.json, shaped as in docs/07-external-apis.md.
Map<String, Object?> truncgilJson() => {
  'Update_Date': '2026-10-21 23:20:01',
  'GRA': {'Buying': 6593.07, 'Selling': 6593.9, 'Type': 'Gold', 'Name': 'GRAMALTIN'},
  'CEYREKALTIN': {'Buying': 10520.69, 'Selling': 10761.15},
  'YARIMALTIN': {'Buying': 21041.38, 'Selling': 21522.3},
  'TAMALTIN': {'Buying': 41950.0, 'Selling': 42850.0},
  'CUMHURIYETALTINI': {'Buying': 43100.0, 'Selling': 43900.0},
  'YIA': {'Buying': 5890.0, 'Selling': 0},
  'GUMUS': {'Buying': 78.1, 'Selling': 78.7},
  'USD': {'Buying': 49.5927, 'Selling': 49.6069, 'Type': 'Currency'},
  'EUR': {'Buying': 54.1, 'Selling': 54.3},
  'GBP': {'Buying': 62.3, 'Selling': 62.5},
};

Map<String, Object?> coingeckoJson() => {
  'bitcoin': {'try': 4190673},
  'ethereum': {'try': 123592.5},
  'tether': {'try': 41.9},
  'solana': {'try': 8650},
  'ripple': {'try': 118},
  'avalanche-2': {'try': 1320},
};

/// TEFAS fonFiyatBilgiGetir for KLU: two published days and today's 0 row.
Map<String, Object?> tefasJson() => {
  'errorCode': null,
  'errorMessage': null,
  'resultList': [
    {'fonKodu': 'KLU', 'tarih': '2026-11-19', 'fiyat': 5.275769},
    {'fonKodu': 'KLU', 'tarih': '2026-11-20', 'fiyat': 5.280645},
    {'fonKodu': 'KLU', 'tarih': '2026-11-21', 'fiyat': 0},
  ],
};

/// İş Yatırım HisseTekil for ASELS: two sessions and a row with no close.
Map<String, Object?> stockJson() => {
  'ok': true,
  'errorCode': null,
  'value': [
    {'HGDG_HS_KODU': 'ASELS', 'HGDG_TARIH': '19-11-2026', 'HGDG_KAPANIS': 337.0},
    {'HGDG_HS_KODU': 'ASELS', 'HGDG_TARIH': '20-11-2026', 'HGDG_KAPANIS': 327.0},
    {'HGDG_HS_KODU': 'ASELS', 'HGDG_TARIH': '21-11-2026', 'HGDG_KAPANIS': null},
  ],
};

/// One fake server for all APIs. Each source answers with [Answer]; set
/// them per test, they can change between refreshes.
class FakeServer {
  Answer truncgil = Answer.json(truncgilJson());
  Answer coingecko = Answer.json(coingeckoJson());

  /// Yahoo symbol → price; null makes every Yahoo request fail.
  Map<String, double>? yahoo;
  Answer tefas = Answer.json(tefasJson());
  Answer stocks = Answer.json(stockJson());
  final requests = <http.Request>[];

  late final client = MockClient((req) {
    requests.add(req);
    if (req.url.host == 'query1.finance.yahoo.com') return _yahoo(req.url);
    final a = switch (req.url.host) {
      'finans.truncgil.com' => truncgil,
      'www.tefas.gov.tr' => tefas,
      'www.isyatirim.com.tr' => stocks,
      _ => coingecko,
    };
    return a.respond();
  });

  Future<http.Response> _yahoo(Uri url) async {
    final prices = yahoo;
    if (prices == null) return http.Response('', 500);
    final price = prices[Uri.decodeComponent(url.pathSegments.last)];
    return http.Response(
      jsonEncode({
        'chart': {
          'result': price == null
              ? null
              : [
                  {
                    'meta': {'regularMarketPrice': price},
                  },
                ],
        },
      }),
      200,
    );
  }

  LivePriceRepository repository({AppDatabase? db}) => LivePriceRepository(
    db: db,
    truncgil: TruncgilApi(client: client, policy: fast),
    coingecko: CoinGeckoApi(client: client, policy: fast),
    yahoo: YahooCryptoApi(client: client, policy: fast),
    tefas: TefasApi(client: client, policy: fast),
    stocks: StockApi(client: client, policy: fast, now: () => DateTime(2026, 11, 21, 12)),
  );
}

class Answer {
  Answer.json(Object json) : status = 200, body = jsonEncode(json), hang = false;
  Answer.status(this.status) : body = '', hang = false;
  Answer.body(this.body) : status = 200, hang = false;
  Answer.hang() : status = 0, body = '', hang = true;

  final int status;
  final String body;
  final bool hang;

  Future<http.Response> respond() => hang
      ? Completer<http.Response>().future
      : Future.value(
          http.Response.bytes(
            utf8.encode(body),
            status,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        );
}

void main() {
  late FakeServer server;
  setUp(() => server = FakeServer());

  test('both sources up: every instrument priced, nothing failed', () async {
    final snap = await server.repository().refresh();
    expect(snap.prices.keys.toSet(), priced);
    expect(snap.failed, isEmpty);
    expect(snap.prices['gram'], closeTo((6593.07 + 6593.9) / 2, 1e-9)); // mid price
    expect(snap.prices['bilezik'], 5890.0); // no Selling: the Buying price
    expect(snap.prices['USD'], closeTo(49.5998, 1e-9));
    expect(snap.prices['BTC'], 4190673.0);
    expect(snap.prices['ETH'], 123592.5);
    expect(snap.isStale(DateTime.now()), isFalse);
  });

  test('requests: Truncgil with a User-Agent, CoinGecko for every coin in ₺', () async {
    await server.repository().refresh();
    final t = server.requests.singleWhere((r) => r.url.host == 'finans.truncgil.com');
    expect(t.url.path, '/v4/today.json');
    expect(t.headers['User-Agent'], 'Birikim/1.0');
    final c = server.requests.singleWhere((r) => r.url.host == 'api.coingecko.com');
    expect(c.url.path, '/api/v3/simple/price');
    expect(c.url.queryParameters['vs_currencies'], 'try');
    expect(c.url.queryParameters['ids']!.split(',').toSet(), {
      'bitcoin',
      'ethereum',
      'tether',
      'solana',
      'ripple',
      'avalanche-2',
    });
  });

  test('Truncgil feed: mid prices, metadata skipped, update time parsed', () async {
    final r = await TruncgilApi(client: server.client, policy: fast).fetchToday();
    expect(r.prices.containsKey('Update_Date'), isFalse);
    expect(r.prices['CEYREKALTIN'], closeTo((10520.69 + 10761.15) / 2, 1e-9));
    expect(r.updatedAt, DateTime(2026, 10, 21, 23, 20, 1));
  });

  test('Truncgil down: gold and FX keep their last price and its time', () async {
    final repo = server.repository();
    final first = await repo.refresh();

    server.truncgil = Answer.status(503);
    server.coingecko = Answer.json({
      ...coingeckoJson(),
      'bitcoin': {'try': 4200000},
    });
    final snap = await repo.refresh();
    expect(snap.failed, gold);
    expect(snap.prices['gram'], first.prices['gram']);
    expect(snap.lastKnownAt['gram'], first.asOf);
    expect(snap.lastKnownAt.keys.toSet(), gold);
    expect(snap.prices['BTC'], 4200000.0); // crypto is fresh
    expect(snap.asOf.isBefore(first.asOf), isFalse);
  });

  test('a 503 is retried once before the source counts as down', () async {
    server.truncgil = Answer.status(503);
    await server.repository().refresh();
    expect(server.requests.where((r) => r.url.host == 'finans.truncgil.com'), hasLength(2));
  });

  test('CoinGecko errors on a first run: crypto failed, no price invented', () async {
    server.coingecko = Answer.status(500);
    final snap = await server.repository().refresh();
    expect(snap.failed, crypto);
    expect(snap.prices.keys.toSet(), gold);
    expect(snap.lastKnownAt, isEmpty);
  });

  test('a coin missing from the answer fails alone', () async {
    server.coingecko = Answer.json(coingeckoJson()..remove('avalanche-2'));
    final snap = await server.repository().refresh();
    expect(snap.failed, {'AVAX'});
    expect(snap.prices.containsKey('AVAX'), isFalse);
  });

  test('a hung source times out and the rest still arrives', () async {
    server.truncgil = Answer.hang();
    final watch = Stopwatch()..start();
    final snap = await server.repository().refresh();
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    expect(snap.failed, gold);
    expect(snap.prices.keys.toSet(), crypto);
  });

  test('an unexpected body counts as a failure, not a crash', () async {
    server.truncgil = Answer.body('<html>Bakım çalışması</html>');
    server.coingecko = Answer.json(['not', 'a', 'map']);
    final snap = await server.repository().refresh();
    expect(snap.prices, isEmpty);
    expect(snap.failed, priced);
  });

  test('everything down on a fresh install: all failed, nothing priced', () async {
    server
      ..truncgil = Answer.status(500)
      ..coingecko = Answer.status(500);
    final repo = server.repository();
    final snap = await repo.refresh();
    expect(snap.prices, isEmpty);
    expect(snap.failed, priced);
    expect(snap.lastKnownAt, isEmpty);
    expect((await repo.loadCached()).prices, isEmpty);
  });

  test('everything down later: last prices, dated when they were fetched', () async {
    final repo = server.repository();
    final first = await repo.refresh();
    server
      ..truncgil = Answer.hang()
      ..coingecko = Answer.status(502);
    final snap = await repo.refresh();
    expect(snap.prices, first.prices);
    expect(snap.failed, priced);
    expect(snap.asOf, first.asOf); // so a day later the chip says "eski"
  });

  test('loadCached returns the last successful fetch', () async {
    final repo = server.repository();
    final first = await repo.refresh();
    final cached = await repo.loadCached();
    expect(cached.prices, first.prices);
    expect(cached.asOf, first.asOf);
    expect(cached.failed, isEmpty);
  });

  group('funds (TEFAS)', () {
    test('a held fund is priced with the day it is for, skipping the 0 row', () async {
      final snap = await server.repository().refresh(listed: {'fund:KLU'});
      expect(snap.prices['fund:KLU'], 5.280645);
      expect(snap.priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
      expect(snap.failed, isEmpty);
    });

    test('the request names the fund and sends the site headers', () async {
      await server.repository().fetchListed({'fund:KLU'});
      final r = server.requests.singleWhere((r) => r.url.host == 'www.tefas.gov.tr');
      expect(r.method, 'POST');
      expect(r.url.path, '/api/funds/fonFiyatBilgiGetir');
      expect(jsonDecode(r.body), {'fonKodu': 'KLU', 'dil': 'TR', 'periyod': 1});
      expect(r.headers['Content-Type'], startsWith('application/json'));
      expect(r.headers['Origin'], 'https://www.tefas.gov.tr');
      expect(r.headers['Referer'], 'https://www.tefas.gov.tr/');
      expect(r.headers['User-Agent'], 'Birikim/1.0');
    });

    test('TEFAS down: the fund keeps its last price and is flagged', () async {
      final repo = server.repository();
      await repo.refresh(listed: {'fund:KLU'});
      server.tefas = Answer.status(503);
      final snap = await repo.refresh(listed: {'fund:KLU'});
      expect(snap.prices['fund:KLU'], 5.280645);
      expect(snap.failed, {'fund:KLU'});
      expect(snap.lastKnownAt, contains('fund:KLU'));
    });

    test('an unknown fund is left out, not priced at 0', () async {
      server.tefas = Answer.json({'errorCode': null, 'resultList': <Object>[]});
      expect(await server.repository().fetchListed({'fund:ZZZQ'}), isEmpty);
      final snap = await server.repository().refresh(listed: {'fund:ZZZQ'});
      expect(snap.prices.containsKey('fund:ZZZQ'), isFalse);
      expect(snap.failed, {'fund:ZZZQ'});
    });

    test('a fund fetched on its own is remembered as its last known price', () async {
      final repo = server.repository();
      await repo.fetchListed({'fund:KLU'});
      expect((await repo.loadCached()).prices['fund:KLU'], 5.280645);
    });

    test('a TEFAS error message counts as a failure', () {
      expect(
        () => TefasApi.decodeRows(jsonEncode({'errorCode': 'E1', 'errorMessage': 'Hata'})),
        throwsFormatException,
      );
    });

    test('TEFAS failing does not hold up gold, FX and crypto', () async {
      server.tefas = Answer.hang();
      final snap = await server.repository().refresh(listed: {'fund:KLU'});
      expect(snap.prices.keys.toSet(), priced);
      expect(snap.failed, {'fund:KLU'});
    });
  });

  group('stocks (İş Yatırım)', () {
    test('a held stock is priced at the last close, with its day', () async {
      final snap = await server.repository().refresh(listed: {'stock:ASELS', 'fund:KLU'});
      expect(snap.prices['stock:ASELS'], 327.0);
      expect(snap.priceDays['stock:ASELS'], DateTime.utc(2026, 11, 20));
      expect(snap.prices['fund:KLU'], 5.280645);
      expect(snap.failed, isEmpty);
    });

    test('the request asks for two weeks of closes up to today', () async {
      await server.repository().fetchListed({'stock:ASELS'});
      final r = server.requests.singleWhere((r) => r.url.host == 'www.isyatirim.com.tr');
      expect(r.method, 'GET');
      expect(r.url.path, '/_layouts/15/Isyatirim.Website/Common/Data.aspx/HisseTekil');
      expect(r.url.queryParameters, {
        'hisse': 'ASELS',
        'startdate': '07-11-2026',
        'enddate': '21-11-2026',
      });
      expect(r.headers['User-Agent'], 'Birikim/1.0');
    });

    test('an unknown ticker gets no price', () async {
      server.stocks = Answer.json({'ok': true, 'value': <Object>[]});
      expect(await server.repository().fetchListed({'stock:XXXXX'}), isEmpty);
    });

    test('İş Yatırım refusing counts as a failure, with the last price kept', () async {
      final repo = server.repository();
      await repo.refresh(listed: {'stock:ASELS'});
      server.stocks = Answer.json({'ok': false, 'errorDescription': 'Hata'});
      final snap = await repo.refresh(listed: {'stock:ASELS'});
      expect(snap.prices['stock:ASELS'], 327.0);
      expect(snap.failed, {'stock:ASELS'});
    });
  });

  group('last known prices in sqflite (US-2.10)', () {
    final factory = ffiFactory();
    late String path;
    setUp(() async => path = dbPath(await tempDbDir(addTearDown)));

    DateTime toMs(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);

    Future<AppDatabase> open() async {
      final db = await AppDatabase.open(path: path, factory: factory);
      addTearDown(db.close);
      return db;
    }

    test('prices and fund and stock days survive a restart', () async {
      final db = await open();
      final first = await server.repository(db: db).refresh(listed: {'fund:KLU', 'stock:ASELS'});
      await db.close();

      // A new app run: new database connection, new repository, no network.
      server
        ..truncgil = Answer.status(500)
        ..coingecko = Answer.status(500);
      final cached = await server.repository(db: await open()).loadCached();
      expect(cached.prices, first.prices);
      expect(cached.asOf, toMs(first.asOf)); // stored to the millisecond
      expect(cached.failed, isEmpty);
      expect(cached.priceDays, {
        'fund:KLU': DateTime.utc(2026, 11, 20),
        'stock:ASELS': DateTime.utc(2026, 11, 20),
      });
      expect(server.requests.where((r) => r.url.host == 'finans.truncgil.com'), hasLength(1));
    });

    test('after a restart a failed refresh falls back to the stored prices', () async {
      final db = await open();
      final first = await server.repository(db: db).refresh(listed: {'fund:KLU'});
      await db.close();

      server
        ..truncgil = Answer.status(500)
        ..coingecko = Answer.status(500)
        ..tefas = Answer.status(500);
      final snap = await server.repository(db: await open()).refresh(listed: {'fund:KLU'});
      expect(snap.prices, first.prices);
      expect(snap.failed, {...priced, 'fund:KLU'});
      expect(snap.lastKnownAt['gram'], toMs(first.asOf));
      expect(snap.asOf, toMs(first.asOf));
      expect(snap.priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
    });

    test('a stock fetched on its own is stored with its day', () async {
      final db = await open();
      await server.repository(db: db).fetchListed({'stock:ASELS'});
      final cached = await server.repository(db: db).loadCached();
      expect(cached.prices, {'stock:ASELS': 327.0});
      expect(cached.priceDays, {'stock:ASELS': DateTime.utc(2026, 11, 20)});
    });
  });

  test('memory cache: a failed fund keeps the day of its last price', () async {
    final repo = server.repository();
    await repo.refresh(listed: {'fund:KLU'});
    server.tefas = Answer.status(503);
    final snap = await repo.refresh(listed: {'fund:KLU'});
    expect(snap.priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
    expect((await repo.loadCached()).priceDays['fund:KLU'], DateTime.utc(2026, 11, 20));
  });

  group('Yahoo fallback for crypto', () {
    const yahooPrices = {
      'USDTRY=X': 50.0,
      'BTC-USD': 62000.0,
      'ETH-USD': 1700.0,
      'USDT-USD': 1.0,
      'SOL-USD': 73.0,
      'XRP-USD': 0.97,
      'AVAX-USD': 6.8,
    };
    bool isYahoo(http.Request r) => r.url.host == 'query1.finance.yahoo.com';

    test('CoinGecko up: Yahoo is not asked', () async {
      server.yahoo = yahooPrices;
      await server.repository().refresh();
      expect(server.requests.where(isYahoo), isEmpty);
    });

    test('CoinGecko connection fails: crypto comes from Yahoo in ₺', () async {
      server.coingecko = Answer.status(500);
      server.yahoo = yahooPrices;
      final snap = await server.repository().refresh();
      expect(snap.failed, isEmpty);
      expect(snap.prices['BTC'], closeTo(62000 * 50, 1e-6));
      expect(snap.prices['AVAX'], closeTo(6.8 * 50, 1e-9));
    });

    test('CoinGecko misses one coin: Yahoo fills only that one', () async {
      server.coingecko = Answer.json(coingeckoJson()..remove('avalanche-2'));
      server.yahoo = yahooPrices;
      final snap = await server.repository().refresh();
      expect(snap.failed, isEmpty);
      expect(snap.prices['BTC'], 4190673.0); // still CoinGecko's
      expect(snap.prices['AVAX'], closeTo(6.8 * 50, 1e-9));
      final asked = server.requests.where(isYahoo).map((r) => r.url.pathSegments.last).toSet();
      expect(asked, {'USDTRY=X', 'AVAX-USD'});
    });

    test('a coin Yahoo has no price for stays failed', () async {
      server.coingecko = Answer.status(500);
      server.yahoo = {...yahooPrices}..remove('SOL-USD');
      final snap = await server.repository().refresh();
      expect(snap.failed, {'SOL'});
    });

    test('no USD/TRY from Yahoo: crypto is reported failed', () async {
      server.coingecko = Answer.status(500);
      server.yahoo = {...yahooPrices}..remove('USDTRY=X');
      final snap = await server.repository().refresh();
      expect(snap.failed, crypto);
    });

    test('both fail: crypto is reported failed', () async {
      server.coingecko = Answer.status(500);
      final snap = await server.repository().refresh();
      expect(snap.failed, crypto);
    });
  });
}
