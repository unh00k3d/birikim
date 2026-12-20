// Fund and stock history (US-7.7): LivePriceRepository.syncHistory against
// fake TEFAS and İş Yatırım servers and a temporary sqflite database, and
// the TEFAS fund list kept in sqflite. No real network calls.
import 'dart:async';
import 'dart:convert';

import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/remote/coingecko_api.dart';
import 'package:birikim/data/remote/frankfurter_api.dart';
import 'package:birikim/data/remote/http_retry.dart';
import 'package:birikim/data/remote/stock_api.dart';
import 'package:birikim/data/remote/tefas_api.dart';
import 'package:birikim/data/remote/truncgil_api.dart';
import 'package:birikim/data/repositories/listed_catalog_repository.dart';
import 'package:birikim/data/repositories/live_price_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/no_yahoo.dart';
import 'support/ffi_database.dart';

const fast = RetryPolicy(timeout: Duration(milliseconds: 200), backoff: Duration.zero);

bool _weekday(DateTime d) => d.weekday != DateTime.saturday && d.weekday != DateTime.sunday;

/// A fund's price on [day]: distinct per day.
double fundOn(DateTime day) => 1 + day.difference(DateTime.utc(2020)).inDays / 1000;

/// A stock's close on [day].
double stockOn(DateTime day) => 100 + day.difference(DateTime.utc(2020)).inDays / 10;

class ListedServer {
  ListedServer(this.now);

  /// The fake clock; tests move it forward.
  DateTime now;

  /// Funds TEFAS knows, with the day each was launched.
  Map<String, DateTime> funds = {'KLU': DateTime.utc(2015)};

  /// Stocks İş Yatırım knows.
  Set<String> stocks = {'ASELS'};

  /// İş Yatırım fails from this request on (1 = the first).
  int? stockFailsFrom;

  final requests = <http.Request>[];

  Iterable<http.Request> get tefas => requests.where((r) => r.url.host == 'www.tefas.gov.tr');
  Iterable<http.Request> get isyatirim =>
      requests.where((r) => r.url.host == 'www.isyatirim.com.tr');

  DateTime get today => DateTime.utc(now.year, now.month, now.day);

  late final client = MockClient((req) async {
    requests.add(req);
    if (req.url.host == 'www.tefas.gov.tr') return _json(_tefas(req));
    if (req.url.host == 'www.isyatirim.com.tr') {
      if (stockFailsFrom != null && isyatirim.length >= stockFailsFrom!) {
        return http.Response('', 500);
      }
      return _json(_isyatirim(req.url));
    }
    return http.Response('', 404); // gold, FX, crypto: not under test here
  });

  /// `periyod` months back to today; today's row is 0 (not published yet).
  Map<String, Object?> _tefas(http.Request req) {
    final body = jsonDecode(req.body) as Map<String, dynamic>;
    final launch = funds[body['fonKodu']];
    final months = body['periyod'] as int;
    final from = DateTime.utc(today.year, today.month - months, today.day);
    return {
      'resultList': [
        if (launch != null)
          for (var d = from; !d.isAfter(today); d = d.add(const Duration(days: 1)))
            if (_weekday(d) && !d.isBefore(launch))
              {
                'fonKodu': body['fonKodu'],
                'tarih': '${isoDay(d)}T00:00:00',
                'fiyat': d == today ? 0 : fundOn(d),
              },
      ],
    };
  }

  /// Trading days between `startdate` and `enddate` (dd-MM-yyyy), at most
  /// two years at a time; closes of past sessions only.
  Map<String, Object?> _isyatirim(Uri url) {
    DateTime parse(String s) {
      final [d, m, y] = s.split('-').map(int.parse).toList();
      return DateTime.utc(y, m, d);
    }

    final from = parse(url.queryParameters['startdate']!);
    final to = parse(url.queryParameters['enddate']!);
    expect(to.difference(from), lessThan(StockApi.maxChunk));
    final known = stocks.contains(url.queryParameters['hisse']);
    String dmy(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
    return {
      'ok': true,
      'value': [
        if (known)
          for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1)))
            if (_weekday(d) && d.isBefore(today))
              {'HGDG_TARIH': dmy(d), 'HGDG_KAPANIS': stockOn(d)},
      ],
    };
  }

  static http.Response _json(Object json) => http.Response.bytes(
    utf8.encode(jsonEncode(json)),
    200,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  LivePriceRepository repository(AppDatabase db) => LivePriceRepository(
    db: db,
    truncgil: TruncgilApi(client: client, policy: fast),
    yahoo: noYahoo(),
    coingecko: CoinGeckoApi(client: client, policy: fast),
    frankfurter: FrankfurterApi(client: client, policy: fast),
    tefas: TefasApi(client: client, policy: fast),
    stocks: StockApi(client: client, policy: fast, now: () => now),
    now: () => now,
    historyPause: Duration.zero,
  );
}

void main() {
  final factory = ffiFactory();
  late AppDatabase db;
  late ListedServer server;

  // Monday 23 Nov 2026, afternoon.
  final monday = DateTime(2026, 11, 23, 15);

  setUp(() async {
    final path = dbPath(await tempDbDir(addTearDown));
    db = await AppDatabase.open(path: path, factory: factory);
    addTearDown(db.close);
    server = ListedServer(monday);
  });

  Future<void> sync(Set<String> listed) => server.repository(db).syncHistory(listed: listed);

  Map<String, Object?> tefasBody(http.Request r) => jsonDecode(r.body) as Map<String, dynamic>;

  group('first sync', () {
    test('fund: five years of published prices, the zero row of today skipped', () async {
      await sync({'fund:KLU'});
      final klu = await db.loadHistory('fund:KLU');
      expect(klu.keys.first, '2021-11-23');
      expect(klu.keys.last, '2026-11-20'); // Friday; today's 0 is left out
      expect(klu.keys.where((d) => !_weekday(parseDay(d))), isEmpty);
      expect(klu['2026-11-20'], fundOn(DateTime.utc(2026, 11, 20)));
      expect(server.tefas.map(tefasBody), [
        {'fonKodu': 'KLU', 'dil': 'TR', 'periyod': 60},
      ]);
    });

    test('stock: two-year chunks, oldest first, up to yesterday', () async {
      await sync({'stock:ASELS'});
      final ranges = [
        for (final r in server.isyatirim)
          (r.url.queryParameters['startdate'], r.url.queryParameters['enddate']),
      ];
      expect(ranges, [
        ('23-11-2021', '22-11-2023'),
        ('23-11-2023', '21-11-2025'),
        ('22-11-2025', '22-11-2026'),
      ]);
      final asels = await db.loadHistory('stock:ASELS');
      expect(asels.keys.first, '2021-11-23');
      expect(asels.keys.last, '2026-11-20');
      expect(asels['2023-11-22'], stockOn(DateTime.utc(2023, 11, 22)));
      expect(asels['2023-11-23'], stockOn(DateTime.utc(2023, 11, 23)));
    });

    test('a young fund keeps the days since its launch', () async {
      server.funds['YNG'] = DateTime.utc(2025, 6, 2);
      await sync({'fund:YNG'});
      expect((await db.loadHistory('fund:YNG')).keys.first, '2025-06-02');
    });

    test('an unknown fund or stock stores nothing', () async {
      await sync({'fund:ZZZQ', 'stock:XXXXX'});
      expect(await db.loadHistory('fund:ZZZQ'), isEmpty);
      expect(await db.loadHistory('stock:XXXXX'), isEmpty);
    });
  });

  group('later syncs', () {
    test('the next day only asks for the newest days', () async {
      server.funds['YNG'] = DateTime.utc(2025, 6, 2);
      await sync({'fund:KLU', 'fund:YNG', 'stock:ASELS'});
      final before = server.requests.length;

      server.now = DateTime(2026, 11, 24, 15); // Tuesday
      await sync({'fund:KLU', 'fund:YNG', 'stock:ASELS'});
      final next = server.requests.skip(before).toList();
      expect(next.where((r) => r.url.host == 'www.tefas.gov.tr').map(tefasBody), [
        {'fonKodu': 'KLU', 'dil': 'TR', 'periyod': 1},
        {'fonKodu': 'YNG', 'dil': 'TR', 'periyod': 1},
      ]);
      final stock = next.where((r) => r.url.host == 'www.isyatirim.com.tr').single;
      expect(stock.url.queryParameters['startdate'], '21-11-2026');
      expect(stock.url.queryParameters['enddate'], '23-11-2026');
      expect((await db.loadHistory('fund:KLU')).keys.last, '2026-11-23');
      expect((await db.loadHistory('stock:ASELS')).keys.last, '2026-11-23');
      expect((await db.loadHistory('fund:YNG')).keys.first, '2025-06-02');
    });

    test('on Monday, with Friday\'s price the latest, nothing is asked', () async {
      server.now = DateTime(2026, 11, 21, 10); // Saturday
      await sync({'fund:KLU', 'stock:ASELS'});
      server.now = monday;
      final repo = server.repository(db);
      await repo.fetchListed({'fund:KLU', 'stock:ASELS'}); // latest: Friday
      final before = server.tefas.length + server.isyatirim.length;
      await repo.syncHistory(listed: {'fund:KLU', 'stock:ASELS'});
      expect(server.tefas.length + server.isyatirim.length, before);
    });

    test('a second sync the same day asks nothing; a new fund is fetched', () async {
      final repo = server.repository(db);
      await repo.syncHistory(listed: {'fund:KLU'});
      final before = server.requests.length;
      await repo.syncHistory(listed: {'fund:KLU'});
      expect(server.requests.length, before);

      server.funds['MAC'] = DateTime.utc(2010);
      await repo.syncHistory(listed: {'fund:KLU', 'fund:MAC'});
      expect(server.tefas.skip(1).map(tefasBody).map((b) => b['fonKodu']), ['MAC']);
      expect(await db.loadHistory('fund:MAC'), isNotEmpty);
    });

    test('a fund asked for while the catalogue syncs is not held up by it', () async {
      // CoinGecko answers only when the gate opens: the catalogue run is
      // still going, as in the first minute after the app starts.
      final gate = Completer<void>();
      final repo = LivePriceRepository(
        db: db,
        yahoo: noYahoo(),
        coingecko: CoinGeckoApi(
          client: MockClient((_) async {
            await gate.future;
            return http.Response('', 500);
          }),
          policy: const RetryPolicy(retries: 0),
        ),
        frankfurter: FrankfurterApi(client: server.client, policy: fast),
        truncgil: TruncgilApi(client: server.client, policy: fast),
        tefas: TefasApi(client: server.client, policy: fast),
        stocks: StockApi(client: server.client, policy: fast, now: () => server.now),
        now: () => server.now,
        historyPause: Duration.zero,
      );
      final catalogue = repo.syncHistory();
      await repo.syncHistory(listed: {'fund:KLU'}, catalogue: false);
      expect(await db.loadHistory('fund:KLU'), isNotEmpty);

      // A refresh's call with a held stock while the run goes on.
      final held = repo.syncHistory(listed: {'stock:ASELS'});
      gate.complete();
      await Future.wait([catalogue, held]);
      expect(await db.loadHistory('stock:ASELS'), isNotEmpty);
    });

    test('a failed stock chunk keeps the earlier ones; the next run goes on', () async {
      server.stockFailsFrom = 2;
      await sync({'stock:ASELS'});
      expect((await db.loadHistory('stock:ASELS')).keys.last, '2023-11-22');

      server
        ..stockFailsFrom = null
        ..now = DateTime(2026, 11, 24, 15);
      final before = server.isyatirim.length;
      await sync({'stock:ASELS'});
      expect(server.isyatirim.skip(before).first.url.queryParameters['startdate'], '23-11-2023');
      final asels = await db.loadHistory('stock:ASELS');
      expect(asels.keys.first, '2021-11-23');
      expect(asels.keys.last, '2026-11-23');
    });

    test('a failing fund leaves the stock to sync', () async {
      final repo = LivePriceRepository(
        db: db,
        truncgil: TruncgilApi(client: server.client, policy: fast),
        yahoo: noYahoo(),
        coingecko: CoinGeckoApi(client: server.client, policy: fast),
        frankfurter: FrankfurterApi(client: server.client, policy: fast),
        tefas: TefasApi(client: MockClient((_) async => http.Response('', 500)), policy: fast),
        stocks: StockApi(client: server.client, policy: fast, now: () => server.now),
        now: () => server.now,
        historyPause: Duration.zero,
      );
      await repo.syncHistory(listed: {'fund:KLU', 'stock:ASELS'});
      expect(await db.loadHistory('fund:KLU'), isEmpty);
      expect(await db.loadHistory('stock:ASELS'), isNotEmpty);
    });
  });

  test('a past-dated fund or stock purchase gets that day\'s price', () async {
    final repo = server.repository(db);
    await repo.syncHistory(listed: {'fund:KLU', 'stock:ASELS'});
    final wednesday = DateTime.utc(2024, 3, 13);
    expect(await repo.priceOn('fund:KLU', wednesday), (price: fundOn(wednesday), day: wednesday));
    // A Sunday: Friday's close.
    final friday = DateTime.utc(2024, 3, 15);
    expect(await repo.priceOn('stock:ASELS', DateTime.utc(2024, 3, 17)), (
      price: stockOn(friday),
      day: friday,
    ));
  });

  group('fund list in sqflite', () {
    const list = [
      FundInfo(code: 'KLU', title: 'Kuveyt Türk Para Piyasası', category: 'Para Piyasası'),
      FundInfo(code: 'AFT', title: 'Ak Portföy Yeni Teknolojiler'),
    ];

    test('is stored and read back in order', () async {
      await db.saveFundCatalog(list, monday);
      final got = await db.loadFundCatalog();
      expect(got!.funds.map((f) => (f.code, f.title, f.category)), [
        ('KLU', 'Kuveyt Türk Para Piyasası', 'Para Piyasası'),
        ('AFT', 'Ak Portföy Yeni Teknolojiler', ''),
      ]);
      expect(got.fetchedAt, monday);
      await db.saveFundCatalog(list.sublist(1), monday);
      expect((await db.loadFundCatalog())!.funds.single.code, 'AFT');
    });

    test('survives a restart for a day, then is fetched again', () async {
      final tefas = _CountingTefas(list);
      var now = monday;
      await LiveListedCatalog(db: db, tefas: tefas, now: () => now).funds();
      expect(tefas.calls, 1);

      now = now.add(const Duration(hours: 23)); // a new app run
      final again = await LiveListedCatalog(db: db, tefas: tefas, now: () => now).funds();
      expect(again.map((f) => f.code), ['KLU', 'AFT']);
      expect(tefas.calls, 1);

      now = now.add(const Duration(hours: 2));
      await LiveListedCatalog(db: db, tefas: tefas, now: () => now).funds();
      expect(tefas.calls, 2);
    });

    test('offline, an older stored list is used', () async {
      await db.saveFundCatalog(list, monday.subtract(const Duration(days: 3)));
      final tefas = _CountingTefas(list)..fails = true;
      final got = await LiveListedCatalog(db: db, tefas: tefas, now: () => monday).funds();
      expect(got.map((f) => f.code), ['KLU', 'AFT']);
      expect(tefas.calls, 1);
    });

    test('an empty answer from TEFAS keeps the stored list', () async {
      await db.saveFundCatalog(list, monday.subtract(const Duration(days: 3)));
      // A 200 answer without a resultList (throttling, maintenance).
      final empty = TefasApi.decodeFundList('{"errorCode": null, "resultList": null}');
      final tefas = _CountingTefas(empty);
      final catalog = LiveListedCatalog(db: db, tefas: tefas, now: () => monday);
      expect((await catalog.funds()).map((f) => f.code), ['KLU', 'AFT']);
      expect((await db.loadFundCatalog())!.funds, hasLength(2));
      // Not kept in memory for the day either: the next search asks again.
      await catalog.funds();
      expect(tefas.calls, 2);
    });

    test('offline with nothing stored, the search fails', () async {
      final tefas = _CountingTefas(list)..fails = true;
      await expectLater(LiveListedCatalog(db: db, tefas: tefas).funds(), throwsException);
    });
  });
}

class _CountingTefas extends TefasApi {
  _CountingTefas(this.list);

  final List<FundInfo> list;
  int calls = 0;
  bool fails = false;

  @override
  Future<List<FundInfo>> fetchFundList() async {
    calls++;
    if (fails) throw Exception('offline');
    return list;
  }
}
