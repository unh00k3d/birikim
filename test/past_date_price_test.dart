// Past-date price prefill on S5 (US-5.2): the stored price of the chosen
// day (or the nearest earlier one) fills an untouched price, with a hint
// naming the day; no history leaves the field empty as before.
import 'dart:async';

import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/live_price_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/transaction_form/transaction_form_screen.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/ffi_database.dart';
import 'support/transaction_form_harness.dart';

final _today = dayOnly(DateTime.now());
final _past = _today.subtract(const Duration(days: 90));

/// Answers from [byDay] (instrument → day → price) on the asked day only.
Future<DayPrice?> Function(String, DateTime) _history(Map<String, Map<DateTime, double>> byDay) =>
    (id, day) async => switch (byDay[id]?[day]) {
      final p? => (price: p, day: day),
      _ => null,
    };

TransactionFormViewModel _vm(
  TransactionFormArgs args, {
  Future<DayPrice?> Function(String, DateTime)? pastPriceOn,
  Listenable? prices,
  double live = 10480,
}) => TransactionFormViewModel(
  uid: 'local',
  args: args,
  repository: InMemoryPortfolioRepository(
    holdings: sampleHoldings,
    transactions: sampleTransactions,
  ),
  existing: sampleTransactions.where((t) => t.holdingId == args.holdingId).toList(),
  marketPriceOn: (_, _) => live,
  pastPriceOn: pastPriceOn,
  prices: prices,
);

const _ceyrek = TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1');

void main() {
  group('stored price on a day', () {
    final factory = ffiFactory();
    late LivePriceRepository repo;

    setUp(() async {
      final db = await AppDatabase.open(
        path: dbPath(await tempDbDir(addTearDown)),
        factory: factory,
      );
      addTearDown(db.close);
      // Friday 21 and Monday 24 August 2026 only.
      await db.saveHistory('USD', {'2026-08-21': 41.25, '2026-08-24': 41.4});
      repo = LivePriceRepository(db: db);
    });

    test('a stored day gives its own price', () async {
      final p = await repo.priceOn('USD', DateTime.utc(2026, 8, 24));
      expect(p?.price, 41.4);
      expect(p?.day, DateTime.utc(2026, 8, 24));
    });

    test('a weekend gives the Friday before', () async {
      final p = await repo.priceOn('USD', DateTime.utc(2026, 8, 23));
      expect(p?.price, 41.25);
      expect(p?.day, DateTime.utc(2026, 8, 21));
    });

    test('a day more than a week after the last stored one gives nothing', () async {
      expect(await repo.priceOn('USD', DateTime.utc(2026, 8, 31)), isNotNull);
      expect(await repo.priceOn('USD', DateTime.utc(2026, 9, 1)), isNull);
    });

    test('a day before the history, or without history, gives nothing', () async {
      expect(await repo.priceOn('USD', DateTime.utc(2026, 8, 20)), isNull);
      expect(await repo.priceOn('EUR', DateTime.utc(2026, 8, 24)), isNull);
      expect(await repo.priceOn('fund:KLU', DateTime.utc(2026, 8, 24)), isNull);
    });

    test('without a database or with sample prices there is no past price', () async {
      expect(await LivePriceRepository().priceOn('USD', DateTime.utc(2026, 8, 24)), isNull);
      expect(await SamplePriceRepository().priceOn('USD', DateTime.utc(2026, 8, 24)), isNull);
    });
  });

  group('S5 prefill', () {
    test('a past date prefills its stored price and names the day', () async {
      final vm = _vm(
        _ceyrek,
        pastPriceOn: _history({
          'ceyrek': {_past: 9080},
        }),
      );
      expect(vm.priceText, '10.480,00');
      vm.setDate(_past);
      await pumpEventQueue();
      expect(vm.priceText, '9.080,00');
      expect(vm.marketHint, '${_dmy(_past)} tarihli yaklaşık fiyat: 9.080,00 ₺.');

      // Back to today: today's price again.
      vm.setDate(_today);
      expect(vm.priceText, '10.480,00');
      expect(vm.marketHint, startsWith('Bugünün piyasa fiyatı'));
    });

    test('a fallback day is named as that day', () async {
      final friday = _past.subtract(const Duration(days: 2));
      final vm = _vm(_ceyrek, pastPriceOn: (_, _) async => (price: 9000.0, day: friday))
        ..setDate(_past);
      await pumpEventQueue();
      expect(vm.marketHint, startsWith('${_dmy(friday)} tarihli yaklaşık fiyat'));
    });

    test('no history leaves the price empty and shows no hint', () async {
      final vm = _vm(_ceyrek, pastPriceOn: _history({}))..setDate(_past);
      await pumpEventQueue();
      expect(vm.priceText, isEmpty);
      expect(vm.marketHint, isNull);
    });

    test('a price the user typed is kept', () async {
      final vm = _vm(
        _ceyrek,
        pastPriceOn: _history({
          'ceyrek': {_past: 9080},
        }),
      )..setPrice('9.500');
      vm.setDate(_past);
      await pumpEventQueue();
      expect(vm.priceText, '9.500');
      // The hint still tells the market price of that day.
      expect(vm.marketHint, contains('9.080,00'));
    });

    test('an answer for a date no longer chosen is not used', () async {
      final slow = Completer<DayPrice?>();
      final vm = _vm(_ceyrek, pastPriceOn: (_, _) => slow.future)..setDate(_past);
      vm.setDate(_today);
      slow.complete((price: 9080.0, day: _past));
      await pumpEventQueue();
      expect(vm.priceText, '10.480,00');
    });

    test('a lookup that throws leaves the price empty', () async {
      final vm = _vm(_ceyrek, pastPriceOn: (_, _) async => throw StateError('db'))..setDate(_past);
      await pumpEventQueue();
      expect(vm.priceText, isEmpty);
    });

    test('a day is looked up once, and a live refresh keeps its price', () async {
      var calls = 0;
      final live = ValueNotifier(0);
      final vm = _vm(
        _ceyrek,
        prices: live,
        pastPriceOn: (_, day) async {
          calls++;
          return (price: 9080.0, day: day);
        },
      )..setDate(_past);
      await pumpEventQueue();
      live.value++; // a refresh or a connection change
      vm.setDate(_today);
      vm.setDate(_past);
      await pumpEventQueue();
      expect(calls, 1);
      expect(vm.priceText, '9.080,00');
    });

    test('a day without a price is looked up again once the history arrives', () async {
      final stored = <String, Map<DateTime, double>>{};
      final history = ValueNotifier(0); // the portfolio, told a download ended
      final vm = _vm(
        const TransactionFormArgs(instrumentId: 'fund:MAC'),
        prices: history,
        pastPriceOn: _history(stored),
      )..setDate(_past);
      await pumpEventQueue();
      expect(vm.priceText, isEmpty);

      stored['fund:MAC'] = {_past: 12.5};
      history.value++;
      await pumpEventQueue();
      expect(vm.priceText, '12,50');
      expect(vm.marketHint, contains('tarihli yaklaşık fiyat'));
    });

    test('editing a past transaction keeps its price and shows the hint', () async {
      final tx = PortfolioTransaction(
        id: 'e1',
        holdingId: 'h1',
        date: _past,
        side: TxSide.buy,
        quantity: 2,
        price: 9000,
      );
      final vm = _vm(
        TransactionFormArgs.edit(tx, instrumentId: 'ceyrek'),
        pastPriceOn: _history({
          'ceyrek': {_past: 9080},
        }),
      );
      await pumpEventQueue();
      expect(vm.priceText, '9.000,00');
      expect(vm.marketHint, contains('9.080,00'));
    });

    test('cash is never looked up', () async {
      var calls = 0;
      _vm(
        const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6'),
        pastPriceOn: (_, _) async {
          calls++;
          return null;
        },
      ).setDate(_past);
      await pumpEventQueue();
      expect(calls, 0);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('S5 shows the past price and its hint (${brightness.name})', (tester) async {
      await pumpTransactionForm(
        tester,
        _ceyrek,
        brightness: brightness,
        pastPriceOn: _history({
          'ceyrek': {_past: 9080},
        }),
      );
      final vm = tester
          .element(find.byType(TransactionFormScreen))
          .read<TransactionFormViewModel>();
      vm.setDate(_past);
      await tester.pumpAndSettle();
      expect(find.text('9.080,00'), findsOneWidget);
      expect(find.text('${_dmy(_past)} tarihli yaklaşık fiyat: 9.080,00 ₺.'), findsOneWidget);
    });
  }
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
