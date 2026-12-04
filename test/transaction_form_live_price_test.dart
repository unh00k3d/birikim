import 'package:birikim/core/format/tr_format.dart' as tr;
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/foundation.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/transaction_form_harness.dart';

const _buyCeyrek = TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1');

TransactionFormViewModel _vm(
  ValueNotifier<Map<String, double>> prices, {
  PortfolioTransaction? editing,
}) => TransactionFormViewModel(
  uid: 'local',
  args: TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1', editing: editing),
  repository: InMemoryPortfolioRepository(
    holdings: sampleHoldings,
    transactions: sampleTransactions,
  ),
  existing: sampleTransactions.where((t) => t.holdingId == 'h1').toList(),
  marketPriceOn: (id, _) => prices.value[id],
  prices: prices,
);

void main() {
  group('S5 prefill follows live prices', () {
    test('a price that arrives after opening fills the empty field', () {
      final prices = ValueNotifier<Map<String, double>>({});
      final vm = _vm(prices);
      expect(vm.priceText, isEmpty);
      expect(vm.marketPrice, isNull);
      prices.value = {'ceyrek': 10500};
      expect(vm.priceText, '10.500,00');
      expect(vm.marketPrice, 10500);
      vm.dispose();
    });

    test('a refresh updates an untouched price but never a typed one', () {
      final prices = ValueNotifier<Map<String, double>>({'ceyrek': 10480});
      final vm = _vm(prices);
      prices.value = {'ceyrek': 10520};
      expect(vm.priceText, '10.520,00');
      vm.setPrice('10.300');
      prices.value = {'ceyrek': 10600};
      expect(vm.priceText, '10.300');
      expect(vm.marketPrice, 10600); // the hint still shows the new price
      vm.dispose();
    });

    test('editing keeps the saved price', () {
      final prices = ValueNotifier<Map<String, double>>({'ceyrek': 10480});
      final tx = sampleTransactions.firstWhere((t) => t.holdingId == 'h1');
      final vm = _vm(prices, editing: tx);
      final saved = vm.priceText;
      prices.value = {'ceyrek': 99999};
      expect(vm.priceText, saved);
      vm.dispose();
    });

    test('stops listening when disposed', () {
      final prices = ValueNotifier<Map<String, double>>({'ceyrek': 10480});
      final vm = _vm(prices)..dispose();
      prices.value = {'ceyrek': 10600}; // a listener left behind would throw here
      expect(vm.priceText, '10.480,00');
    });

    testWidgets('the field and hint update when prices land', (tester) async {
      final prices = ValueNotifier<Map<String, double>>({});
      await pumpTransactionForm(tester, _buyCeyrek, livePrices: prices);
      expect(find.textContaining('Bugünün piyasa fiyatı'), findsNothing);

      prices.value = {'ceyrek': 10500};
      await tester.pump();
      expect(find.text('10.500,00'), findsOneWidget);
      expect(
        find.text(
          'Bugünün piyasa fiyatı: ${tr.tl(10500)}. Kuyumcu fiyatınız farklıysa değiştirin.',
        ),
        findsOneWidget,
      );

      await enterField(tester, 'Birim fiyat (₺)', '10.300');
      prices.value = {'ceyrek': 10600};
      await tester.pump();
      expect(find.text('10.300'), findsOneWidget);
      expect(find.text('10.600,00'), findsNothing);
    });
  });
}
