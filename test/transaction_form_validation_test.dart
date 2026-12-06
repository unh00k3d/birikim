// Every S5 validation rule from the handoff, driven through the screen: the
// message in the error box, the red field border, the shake and haptic,
// and that nothing is saved (US-5.4, US-5.6, US-7.4).
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/transaction_form_harness.dart';

const _buyCeyrek = TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1');
const _sellUsd = TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell);

/// A gram gold holding: 10 bought in January, 8 sold in March.
const _gram = MarketHolding(id: 'hx', instrumentId: 'gram');
final _gramBuy = PortfolioTransaction(
  id: 'b',
  holdingId: 'hx',
  date: parseDay('2026-01-10'),
  side: TxSide.buy,
  quantity: 10,
  price: 5000,
);
final _gramSell = PortfolioTransaction(
  id: 's',
  holdingId: 'hx',
  date: parseDay('2026-03-10'),
  side: TxSide.sell,
  quantity: 8,
  price: 6000,
);

/// The box around the S5 field labelled [label].
BoxDecoration _fieldBox(WidgetTester tester, String label) {
  final column = find.ancestor(of: find.text(label), matching: find.byType(Column)).first;
  final box = find.descendant(
    of: column,
    matching: find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          w.constraints?.minHeight == BirikimSize.input,
    ),
  );
  return tester.widget<Container>(box.first).decoration! as BoxDecoration;
}

Color _border(WidgetTester tester, String label) =>
    (_fieldBox(tester, label).border! as Border).top.color;

/// Asserts the error box shows [message] and the form is still open.
void _expectError(String message) {
  expect(find.text(message), findsOneWidget);
  expect(find.text('Kaydet'), findsOneWidget);
}

void main() {
  const light = BirikimColors.light;

  group('S5 validation', () {
    testWidgets('an empty quantity is refused and its field turns red', (tester) async {
      final h = await pumpTransactionForm(tester, _buyCeyrek);
      final before = h.transactions.length;
      expect(_border(tester, 'Miktar (adet)'), light.borderInput);

      await tapSave(tester);
      _expectError('Miktar sıfırdan büyük olmalı.');
      expect(_border(tester, 'Miktar (adet)'), light.negative);
      expect(_border(tester, 'Birim fiyat (₺)'), light.borderInput);
      expect(h.transactions.length, before);
    });

    testWidgets('a zero quantity is refused', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await enterField(tester, 'Miktar (adet)', '0');
      await tapSave(tester);
      _expectError('Miktar sıfırdan büyük olmalı.');
    });

    testWidgets('coins must be whole', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await enterField(tester, 'Miktar (adet)', '1,5');
      await tapSave(tester);
      _expectError('Çeyrek altın için miktar tam sayı olmalı.');
    });

    testWidgets('gram gold takes decimals', (tester) async {
      final h = await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'gram', holdingId: 'h2'),
      );
      await enterField(tester, 'Miktar (gram)', '2,5');
      await tapSave(tester);
      expect(h.transactionsOf('h2').last.quantity, 2.5);
      await waitForToast(tester);
    });

    testWidgets('an empty price is refused and its field turns red', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await enterField(tester, 'Miktar (adet)', '2');
      await enterField(tester, 'Birim fiyat (₺)', '');
      await tapSave(tester);
      _expectError('Birim fiyat sıfırdan büyük olmalı.');
      expect(_border(tester, 'Birim fiyat (₺)'), light.negative);
      expect(_border(tester, 'Miktar (adet)'), light.borderInput);
    });

    testWidgets('selling more than is held names the limit', (tester) async {
      final h = await pumpTransactionForm(tester, _sellUsd);
      final before = h.transactions.length;
      await enterField(tester, 'Miktar (USD)', '6000');
      await tapSave(tester);
      _expectError('Bu tarihte en fazla 4.500 USD satabilirsiniz.');
      expect(h.transactions.length, before);
    });

    testWidgets('selling exactly what is held is allowed', (tester) async {
      final h = await pumpTransactionForm(tester, _sellUsd);
      await enterField(tester, 'Miktar (USD)', '4.500');
      await tapSave(tester);
      expect(h.transactionsOf('h3').last.quantity, 4500);
      await waitForToast(tester);
    });

    testWidgets('an edited sell is checked without itself', (tester) async {
      // Sample t7 sells 500 of the 5.000 USD held on 14.05.2026.
      final t7 = sampleTransactions.singleWhere((t) => t.id == 't7');
      await pumpTransactionForm(tester, TransactionFormArgs.edit(t7, instrumentId: 'USD'));
      await enterField(tester, 'Miktar (USD)', '5001');
      await tapSave(tester);
      _expectError('Bu tarihte en fazla 5.000 USD satabilirsiniz.');
    });

    testWidgets('an edit that would make a later sell negative is refused', (tester) async {
      final h = await pumpTransactionForm(
        tester,
        TransactionFormArgs.edit(_gramBuy, instrumentId: 'gram'),
        holdings: const [_gram],
        transactions: [_gramBuy, _gramSell],
      );
      await enterField(tester, 'Miktar (gram)', '5');
      await tapSave(tester);
      _expectError('Bu değişiklik sonraki bir satışta eldeki miktarı negatife düşürür.');
      expect(h.transactions.singleWhere((t) => t.id == 'b').quantity, 10);
    });

    testWidgets('TL cash asks for an amount', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6'),
      );
      await tapSave(tester);
      _expectError('Tutar sıfırdan büyük olmalı.');
      expect(_border(tester, 'Tutar (₺)'), light.negative);
    });

    testWidgets('Turkish number formatting is accepted', (tester) async {
      final h = await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'gumus', holdingId: null),
      );
      await enterField(tester, 'Miktar (gram)', '1.000');
      await enterField(tester, 'Birim fiyat (₺)', '5.650,00');
      await enterField(tester, 'Komisyon (₺)', '1.234,5');
      await tapSave(tester);
      final added = h.transactions.last;
      expect((added.quantity, added.price, added.fee), (1000, 5650, 1234.5));
      await waitForToast(tester);
    });

    testWidgets('editing a field clears the error and the red border', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await tapSave(tester);
      expect(find.text('Miktar sıfırdan büyük olmalı.'), findsOneWidget);
      await enterField(tester, 'Miktar (adet)', '2');
      expect(find.text('Miktar sıfırdan büyük olmalı.'), findsNothing);
      expect(_border(tester, 'Miktar (adet)'), isNot(light.negative));
    });

    testWidgets('a date over 10 years ago warns but still saves', (tester) async {
      final old = PortfolioTransaction(
        id: 'old',
        holdingId: 'h1',
        date: parseDay('2012-05-02'),
        side: TxSide.buy,
        quantity: 1,
        price: 300,
      );
      final h = await pumpTransactionForm(
        tester,
        TransactionFormArgs.edit(old, instrumentId: 'ceyrek'),
        transactions: [...sampleTransactions, old],
      );
      expect(find.text('Bu tarih 10 yıldan eski. Doğru olduğundan emin misiniz?'), findsOneWidget);
      await tapSave(tester);
      expect(h.transactions.any((t) => t.id == 'old'), isTrue);
      expect(find.text('S3:h1'), findsOneWidget);
      await waitForToast(tester);
    });

    testWidgets('the date picker stops at today', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await tester.tap(find.text('Tarih'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
      await tester.tap(find.byIcon(Icons.calendar_today_outlined));
      await tester.pumpAndSettle();
      final picker = tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));
      final today = DateTime.now();
      expect(picker.lastDate, DateTime(today.year, today.month, today.day));
    });
  });

  group('S5 error box', () {
    late List<String> haptics;

    setUp(() {
      haptics = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
          return null;
        },
      );
    });

    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    double shakeOffset(WidgetTester tester, String message) {
      final t = tester.widget<Transform>(
        find.ancestor(of: find.text(message), matching: find.byType(Transform)).first,
      );
      return t.transform.getTranslation().x;
    }

    testWidgets('shakes with a heavy haptic on every failed save', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      const message = 'Miktar sıfırdan büyük olmalı.';

      await tester.tap(find.text('Kaydet'));
      await tester.pump(); // the box appears and starts shaking
      await tester.pump(); // first animation frame
      await tester.pump(const Duration(milliseconds: 60));
      expect(shakeOffset(tester, message), isNot(0));
      await tester.pumpAndSettle();
      expect(shakeOffset(tester, message), 0);
      expect(haptics, ['HapticFeedbackType.heavyImpact']);

      // The same error again shakes again.
      await tester.tap(find.text('Kaydet'));
      await tester.pump(); // the box appears and starts shaking
      await tester.pump(); // first animation frame
      await tester.pump(const Duration(milliseconds: 60));
      expect(shakeOffset(tester, message), isNot(0));
      await tester.pumpAndSettle();
      expect(haptics, hasLength(2));
    });

    testWidgets('does not shake when animations are off', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pump();

      await tester.tap(find.text('Kaydet'));
      await tester.pump(); // the box appears and starts shaking
      await tester.pump(); // first animation frame
      await tester.pump(const Duration(milliseconds: 60));
      expect(shakeOffset(tester, 'Miktar sıfırdan büyük olmalı.'), 0);
      expect(haptics, ['HapticFeedbackType.heavyImpact']);
    });

    testWidgets('uses the negative colours in both themes', (tester) async {
      for (final (b, colors) in [
        (Brightness.light, BirikimColors.light),
        (Brightness.dark, BirikimColors.dark),
      ]) {
        await pumpTransactionForm(tester, _sellUsd, brightness: b);
        await enterField(tester, 'Miktar (USD)', '6000');
        await tapSave(tester);
        const message = 'Bu tarihte en fazla 4.500 USD satabilirsiniz.';
        final text = tester.widget<Text>(find.text(message));
        expect(text.style!.color, colors.negativeInk);
        final box = tester.widget<Container>(
          find.ancestor(of: find.text(message), matching: find.byType(Container)).first,
        );
        expect((box.decoration! as BoxDecoration).color, colors.negativeBg);
      }
    });

    testWidgets('scrolls into view on a short screen', (tester) async {
      await pumpTransactionForm(tester, _sellUsd, size: const Size(400, 560));
      await enterField(tester, 'Miktar (USD)', '6000');
      FocusManager.instance.primaryFocus?.unfocus();
      await tapSave(tester);
      final box = tester.getRect(find.text('Bu tarihte en fazla 4.500 USD satabilirsiniz.'));
      final bar = tester.getRect(find.text('Kaydet'));
      expect(box.bottom, lessThan(bar.top));
    });
  });
}
