// Issues found on the phone: the prefilled price, the S5 hints for FX and
// crypto and for a cached price, the deposit's maturity before the
// principal, and toasts over bottom bars.
import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/shared/birikim_toast.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// S5 for [instrumentId] with today's price [market] (full precision).
TransactionFormViewModel _vm(
  String instrumentId, {
  double market = 46.853712,
  bool offline = false,
  DateTime? cachedAt,
  InMemoryPortfolioRepository? repository,
}) => TransactionFormViewModel(
  uid: 'local',
  args: TransactionFormArgs(instrumentId: instrumentId),
  repository: repository ?? InMemoryPortfolioRepository(),
  existing: const [],
  marketPriceOn: (_, _) => market,
  isOffline: () => offline,
  cachedPriceAt: (_) => cachedAt,
);

void main() {
  group('prefilled price', () {
    test('the prefill shows kuruş but saves every digit, so a buy at market gains 0', () async {
      final repo = InMemoryPortfolioRepository();
      final vm = _vm('USD', repository: repo)..setQuantity('1000');
      expect(vm.priceText, '46,85');
      expect(vm.marketHint, contains('${f.price(46.853712)}.'));
      expect(vm.marketHint, contains('${vm.priceText}${f.nbsp}₺'));
      expect(vm.price, 46.853712);
      final saved = await vm.save();
      expect(saved, isNotNull);
      final tx = (await repo.watchTransactions('local').first).single;
      expect(tx.price, 46.853712);
      final r = PortfolioCalculator.evaluateMarket([tx], price: 46.853712);
      expect(r.unrealised, closeTo(0, 1e-9));
    });

    test('editing a buy made at market shows the price as entered and keeps it exact', () async {
      final tx = PortfolioTransaction(
        id: 'e1',
        holdingId: 'h1',
        date: DateTime.utc(2026, 11, 23),
        side: TxSide.buy,
        quantity: 1,
        price: 6009.485,
      );
      final repo = InMemoryPortfolioRepository(transactions: [tx]);
      TransactionFormViewModel edit() => TransactionFormViewModel(
        uid: 'local',
        args: TransactionFormArgs(instrumentId: 'gram', holdingId: 'h1', editing: tx),
        repository: repo,
        existing: [tx],
        marketPriceOn: (_, _) => 6009.485,
      );
      final vm = edit();
      expect(vm.priceText, '6.009,49');
      expect(vm.price, 6009.485);
      expect(await vm.save(), isNotNull);
      expect((await repo.watchTransactions('local').first).single.price, 6009.485);

      final typed = edit()..setPrice('6.009,50');
      expect(typed.price, 6009.5);
    });

    test('a whole-kuruş price still shows two decimals', () {
      expect(_vm('ceyrek', market: 10480).priceText, '10.480,00');
    });

    test('a refresh moves the exact price along with the field', () {
      var market = 46.853712;
      final prices = ValueNotifier(0);
      final vm = TransactionFormViewModel(
        uid: 'local',
        args: const TransactionFormArgs(instrumentId: 'USD'),
        repository: InMemoryPortfolioRepository(),
        existing: const [],
        marketPriceOn: (_, _) => market,
        prices: prices,
      );
      market = 47.104455;
      prices.value++;
      expect(vm.priceText, '47,10');
      expect(vm.price, 47.104455);
    });

    test('a typed price is saved as typed; the shown price retyped stays exact', () {
      final vm = _vm('USD')..setPrice('46,90');
      expect(vm.price, 46.90);
      vm.setPrice('46,85');
      expect(vm.price, 46.853712); // the field shows the market price again
      vm.setPrice('46,851');
      expect(vm.price, 46.851);
    });

    test('a fund keeps its 6 decimals in the field and the hint alike', () {
      final vm = _vm('fund:AFT', market: 5.13967712);
      expect(vm.priceText, '5,139677');
      expect(vm.marketHint, contains('5,139677'));
      expect(vm.price, 5.13967712);
    });
  });

  group('S5 hints', () {
    test('only gold mentions the jeweller', () {
      expect(_vm('gram').marketHint, endsWith('Kuyumcu fiyatınız farklıysa değiştirin.'));
      expect(_vm('gram').noteHint, 'ör. Kuyumcu');
      expect(
        _vm('USD').marketHint,
        'Bugünün piyasa fiyatı: ${f.tl(46.853712)}. Fiyatınız farklıysa değiştirin.',
      );
      expect(_vm('USD').noteHint, 'ör. Döviz bürosu');
      expect(_vm('BTC').marketHint, endsWith('Fiyatınız farklıysa değiştirin.'));
      expect(_vm('BTC').noteHint, 'ör. Borsa');
    });

    test('offline, the cached price is the last known one with its time', () {
      final at = DateTime(2026, 11, 26, 18, 40);
      expect(
        _vm('USD', offline: true, cachedAt: at).marketHint,
        'Son bilinen fiyat (26.11.2026 18:40): ${f.tl(46.853712)}. '
        'Fiyatınız farklıysa değiştirin.',
      );
      expect(_vm('ceyrek', offline: true).marketHint, startsWith('Son bilinen fiyat: '));
    });

    test('a failed live price is the last known one, also online', () {
      final hint = _vm('gram', cachedAt: DateTime(2026, 11, 26, 9, 5)).marketHint;
      expect(hint, startsWith('Son bilinen fiyat (26.11.2026 09:05): '));
      expect(hint, endsWith('Kuyumcu fiyatınız farklıysa değiştirin.'));
    });
  });

  group('deposit form', () {
    test('Vade sonu shows from the start date and term alone', () {
      final vm = DepositFormViewModel(
        uid: 'local',
        repository: InMemoryPortfolioRepository(),
        today: DateTime.utc(2026, 10, 21),
      )..choosePreset(92);
      expect(vm.quote, isNull);
      expect(vm.maturityDate, parseDay('2027-01-21'));
      vm.choosePreset(null);
      expect(vm.maturityDate, isNull);
      vm.setCustom('10');
      expect(vm.maturityDate, parseDay('2026-10-31'));
    });
  });

  testWidgets('a toast sits above the system navigation bar', (tester) async {
    // A 48 dp navigation bar at 3x.
    tester.view.padding = const FakeViewPadding(bottom: 144);
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(1200, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showBirikimToast(context, 'İşlem kaydedildi.'),
                child: const Text('aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle(BirikimMotion.toastIn);
    final screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final toast = tester.getRect(
      find.ancestor(of: find.text('İşlem kaydedildi.'), matching: find.byType(Container)).first,
    );
    // 96 dp above the navigation bar, not above the screen's edge.
    expect(screen - toast.bottom, closeTo(96 + 48, 0.5));
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });
}
