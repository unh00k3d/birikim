import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

TransactionFormViewModel _vm(TransactionFormArgs args) => TransactionFormViewModel(
  uid: 'local',
  args: args,
  repository: InMemoryPortfolioRepository(
    holdings: sampleHoldings,
    transactions: sampleTransactions,
  ),
  existing: sampleTransactions.where((t) => t.holdingId == args.holdingId).toList(),
  marketPriceOn: (_, _) => 100,
);

void main() {
  group('S5 validation state', () {
    test('a failed save shows the first error and counts it', () async {
      final vm = _vm(const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'));
      expect(await vm.save(), isNull);
      expect(vm.error, 'Miktar sıfırdan büyük olmalı.');
      expect(vm.errorCount, 1);
      expect(vm.quantityInvalid, isTrue);
      expect(vm.priceInvalid, isFalse);

      // The same error again still counts, so the box shakes again.
      expect(await vm.save(), isNull);
      expect(vm.errorCount, 2);
    });

    test('any edit clears the error', () async {
      final vm = _vm(const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'));
      await vm.save();
      vm.setNote('x');
      expect(vm.error, isNull);
      expect(vm.quantityInvalid, isFalse);
      await vm.save();
      vm.setDate(DateTime.utc(2026, 1, 1));
      expect(vm.error, isNull);
    });

    test('a future date is refused first', () async {
      final vm = _vm(const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'))
        ..setDate(dayOnly(DateTime.now()).add(const Duration(days: 1)));
      expect(vm.validate()?.message, 'Tarih bugünden sonra olamaz.');
    });

    test('cash asks for an amount, not a quantity', () {
      final vm = _vm(const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6'));
      expect(vm.validate()?.message, 'Tutar sıfırdan büyük olmalı.');
      expect(vm.side, TxSide.buy);
    });

    test('a past date clears the untouched price', () {
      final vm = _vm(const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'));
      expect(vm.priceText, '100,00');
      vm.setDate(DateTime.utc(2026, 1, 1));
      expect(vm.priceText, isEmpty);
      expect(vm.marketPrice, isNull);
    });
  });

  test('editing keeps every stored digit, so an unchanged save changes nothing', () {
    final tx = PortfolioTransaction(
      id: 'e1',
      holdingId: 'h3',
      date: DateTime.utc(2026, 5, 14),
      side: TxSide.sell,
      quantity: 12.123456, // more decimals than USD shows (4)
      price: 5.280645, // more than its 2 price decimals
      fee: 0.125,
    );
    final vm = _vm(TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', editing: tx));
    expect(vm.quantityText, '12,123456');
    // The price reads to its decimals, like the list, but stays exact.
    expect(vm.priceText, '5,28');
    expect(vm.feeText, '0,125');
    expect((vm.quantity, vm.price, vm.fee), (tx.quantity, tx.price, tx.fee));
  });

  test('editing a round price still shows two decimals', () {
    final tx = sampleTransactions.firstWhere((t) => t.holdingId == 'h1');
    final vm = _vm(TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1', editing: tx));
    expect(vm.priceText, '5.650,00');
    expect(vm.quantityText, '4');
  });
}
