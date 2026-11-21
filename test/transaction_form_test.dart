import 'package:birikim/core/format/tr_format.dart' as tr;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/transaction_form_harness.dart';

const _buyCeyrek = TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1');

void main() {
  group('S5 buy and sell', () {
    testWidgets('buy shows the design fields with the price filled in', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      for (final t in [
        'Vazgeç',
        'Alış ekle',
        'Alış',
        'Satış',
        'Enstrüman',
        'Çeyrek altın',
        'Tarih',
        'Miktar (adet)',
        'Birim fiyat (₺)',
        'Komisyon (₺)',
        'Not',
        'Kaydet',
        'Bugünün piyasa fiyatı: 10.480,00 ₺. Kuyumcu fiyatınız farklıysa değiştirin.',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('10.480,00'), findsOneWidget);
      expect(find.text(tr.date(dayOnly(DateTime.now()))), findsOneWidget);
    });

    testWidgets('the summary adds the fee to a buy', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      expect(find.text('—'), findsNWidgets(2)); // Tutar and Toplam
      await enterField(tester, 'Miktar (adet)', '2');
      expect(find.text('Tutar'), findsOneWidget);
      expect(find.text('Komisyon (eklenir)'), findsOneWidget);
      expect(find.text('20.960,00 ₺'), findsNWidgets(2));
      await enterField(tester, 'Komisyon (₺)', '40');
      expect(find.text('20.960,00 ₺'), findsOneWidget);
      expect(find.text('40,00 ₺'), findsOneWidget);
      expect(find.text('21.000,00 ₺'), findsOneWidget);
    });

    testWidgets('switching to Satış retitles the form', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await tester.tap(find.text('Satış'));
      await tester.pumpAndSettle();
      expect(find.text('Satış ekle'), findsOneWidget);
      expect(find.text('Komisyon (düşülür)'), findsOneWidget);
    });

    testWidgets('saving a buy adds it to the holding and opens S3', (tester) async {
      final h = await pumpTransactionForm(tester, _buyCeyrek);
      await enterField(tester, 'Miktar (adet)', '2');
      await enterField(tester, 'Birim fiyat (₺)', '5.650,50');
      await enterField(tester, 'Komisyon (₺)', '12,5');
      await enterField(tester, 'Not', 'Kuyumcu');
      await tapSave(tester);

      final added = h.transactionsOf('h1').last;
      expect(added.side, TxSide.buy);
      expect(added.quantity, 2);
      expect(added.price, 5650.5);
      expect(added.fee, 12.5);
      expect(added.note, 'Kuyumcu');
      expect(find.text('S3:h1'), findsOneWidget);
      expect(find.text('İşlem kaydedildi.'), findsOneWidget);
      await waitForToast(tester);
    });

    testWidgets('a sell shows what is held and the gain it will realise', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell),
      );
      await enterField(tester, 'Miktar (USD)', '500');
      expect(find.text('O tarihte elde'), findsOneWidget);
      expect(find.text('4.500 USD'), findsOneWidget);
      expect(find.text('Gerçekleşecek kâr/zarar'), findsOneWidget);
      final gain = tester.widget<Text>(find.text('+5.555,00 ₺'));
      expect(gain.style!.color, BirikimColors.light.positive);
      expect(find.text('23.425,00 ₺'), findsNWidgets(2));

      await enterField(tester, 'Birim fiyat (₺)', '30');
      final loss = tester.widget<Text>(find.text('−2.870,00 ₺'));
      expect(loss.style!.color, BirikimColors.light.negative);

      // More than is held: no gain to show.
      await enterField(tester, 'Miktar (USD)', '6000');
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('a buy has no realised gain row', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek);
      await enterField(tester, 'Miktar (adet)', '2');
      expect(find.text('O tarihte elde'), findsNothing);
      expect(find.text('Gerçekleşecek kâr/zarar'), findsNothing);
    });

    testWidgets('a sell is saved as a sell', (tester) async {
      final h = await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell),
      );
      expect(find.text('Satış ekle'), findsOneWidget);
      await enterField(tester, 'Miktar (USD)', '500');
      await tapSave(tester);
      final added = h.transactionsOf('h3').last;
      expect(added.side, TxSide.sell);
      expect(added.quantity, 500);
      expect(added.price, 46.85);
      await waitForToast(tester);
    });

    testWidgets('the first purchase creates the holding', (tester) async {
      final h = await pumpTransactionForm(tester, const TransactionFormArgs(instrumentId: 'tam'));
      await enterField(tester, 'Miktar (adet)', '1');
      await tapSave(tester);
      final holding = h.holdings.whereType<MarketHolding>().singleWhere(
        (x) => x.instrumentId == 'tam',
      );
      expect(h.transactionsOf(holding.id).single.price, 41750);
      expect(find.text('S3:${holding.id}'), findsOneWidget);
      await waitForToast(tester);
    });

    testWidgets('Vazgeç leaves without saving', (tester) async {
      final h = await pumpTransactionForm(tester, _buyCeyrek);
      final before = h.transactions.length;
      await enterField(tester, 'Miktar (adet)', '2');
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.text('Ana sayfa'), findsOneWidget);
      expect(h.transactions.length, before);
    });

    testWidgets('TL cash has a single amount field', (tester) async {
      final h = await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6'),
      );
      expect(find.text('Nakit ekle'), findsOneWidget);
      expect(find.text('TL nakit'), findsOneWidget);
      for (final t in ['Alış', 'Enstrüman', 'Birim fiyat (₺)', 'Komisyon (₺)', 'Not', 'Tutar']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      await enterField(tester, 'Tutar (₺)', '5.000');
      expect(find.text('5.000,00 ₺'), findsOneWidget);
      await tapSave(tester);
      final added = h.transactionsOf('h6').last;
      expect((added.quantity, added.price, added.side), (5000, 1, TxSide.buy));
      await waitForToast(tester);
    });

    testWidgets('renders in the dark theme', (tester) async {
      await pumpTransactionForm(tester, _buyCeyrek, brightness: Brightness.dark);
      expect(tester.takeException(), isNull);
      expect(find.text('Alış ekle'), findsOneWidget);
    });
  });
}
