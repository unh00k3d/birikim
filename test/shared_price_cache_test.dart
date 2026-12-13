// Shared daily price cache prices/{day} (US-7.1): what is sent matches the
// shape firestore.rules accepts, and what is read back is checked again,
// since any signed-in user can write the document.
import 'package:birikim/data/repositories/shared_price_cache.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 27, 9, 12);

  group('encode', () {
    test('sends prices, fund and stock days and the server time', () {
      final data = SharedPriceCache.encode(
        {'ceyrek': 10480.5, 'USD': 34.5, 'fund:AFT': 1.234567},
        days: {'fund:AFT': DateTime.utc(2026, 11, 26), 'USD': null},
      )!;
      expect(data.keys, unorderedEquals(['prices', 'days', 'updatedAt']));
      expect(data['prices'], {'ceyrek': 10480.5, 'USD': 34.5, 'fund:AFT': 1.234567});
      expect(data['days'], {'fund:AFT': '2026-11-26'});
      expect(data['updatedAt'], isA<FieldValue>());
    });

    test('leaves out days when no fund or stock was fetched', () {
      final data = SharedPriceCache.encode({'ceyrek': 10480.5})!;
      expect(data.containsKey('days'), isFalse);
    });

    test('drops unknown ids and prices that are not positive', () {
      final data = SharedPriceCache.encode(
        {
          'ceyrek': 10480.5,
          'nope': 1,
          'fund:': 2,
          'fund:a b': 3,
          'USD': 0,
          'EUR': -1,
          'BTC': double.nan,
          'ETH': double.infinity,
        },
        days: {'nope': DateTime.utc(2026, 11, 26)},
      )!;
      expect(data['prices'], {'ceyrek': 10480.5});
      expect(data.containsKey('days'), isFalse);
    });

    test('sends nothing without a valid price or beyond the rules limit', () {
      expect(SharedPriceCache.encode({}), isNull);
      expect(SharedPriceCache.encode({'nope': 1}), isNull);
      final many = {for (var i = 0; i <= SharedPriceCache.maxPrices; i++) 'fund:A$i': 1.0};
      expect(SharedPriceCache.encode(many), isNull);
    });
  });

  group('decode', () {
    test('reads prices, days and the update time', () {
      final at = DateTime(2026, 11, 27, 8, 30);
      final shared = SharedPriceCache.decode({
        'prices': {'ceyrek': 10480.5, 'USD': 34, 'stock:ASELS': 120.4},
        'days': {'stock:ASELS': '2026-11-26'},
        'updatedAt': Timestamp.fromDate(at),
      }, now: now)!;
      expect(shared.prices, {'ceyrek': 10480.5, 'USD': 34.0, 'stock:ASELS': 120.4});
      expect(shared.days, {'stock:ASELS': DateTime.utc(2026, 11, 26)});
      expect(shared.updatedAt, at);
    });

    test('one bad entry does not spoil the rest', () {
      final shared = SharedPriceCache.decode({
        'prices': {'ceyrek': 10480.5, 'USD': 'x', 'EUR': -2, 'nope': 5, 'BTC': null},
        'days': {'ceyrek': 'dün', 'nope': '2026-11-26', 'USD': '2026-11-26'},
        'updatedAt': Timestamp.fromDate(now),
      }, now: now)!;
      expect(shared.prices, {'ceyrek': 10480.5});
      expect(shared.days, isEmpty);
    });

    test('a merge still waiting for the server time counts as now', () {
      final shared = SharedPriceCache.decode({
        'prices': {'ceyrek': 10480.5},
        'updatedAt': null,
      }, now: now)!;
      expect(shared.updatedAt, now);
    });

    test('no document, no prices or a wrong shape gives nothing', () {
      expect(SharedPriceCache.decode(null, now: now), isNull);
      expect(SharedPriceCache.decode({'prices': 5}, now: now), isNull);
      expect(SharedPriceCache.decode({'prices': {}}, now: now), isNull);
      expect(
        SharedPriceCache.decode({
          'prices': {'nope': 1},
        }, now: now),
        isNull,
      );
    });
  });

  test('known ids: the catalogue and valid fund and stock codes', () {
    expect(SharedPriceCache.isKnownId('ceyrek'), isTrue);
    expect(SharedPriceCache.isKnownId('fund:AFT'), isTrue);
    expect(SharedPriceCache.isKnownId('stock:ASELS'), isTrue);
    expect(SharedPriceCache.isKnownId('stock:asels'), isFalse);
    expect(SharedPriceCache.isKnownId('fund:'), isFalse);
    expect(SharedPriceCache.isKnownId('altin'), isFalse);
  });
}
