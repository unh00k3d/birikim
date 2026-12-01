import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/transaction_form_harness.dart';

const _c = BirikimColors.light;

/// Border colour of the input box around the [index]th TextField.
Color _border(WidgetTester tester, int index) {
  final box = tester.widget<Container>(
    find.ancestor(of: find.byType(TextField).at(index), matching: find.byType(Container)).first,
  );
  return (box.decoration! as BoxDecoration).border!.top.color;
}

DepositFormViewModel _deposit() => DepositFormViewModel(
  uid: 'local',
  repository: InMemoryPortfolioRepository(),
  today: DateTime.utc(2026, 10, 21),
);

Future<DepositFormViewModel> _pumpDeposit(WidgetTester tester, {double height = 1200}) async {
  tester.view
    ..physicalSize = Size(400, height)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final vm = _deposit();
  await tester.pumpWidget(
    MaterialApp(
      theme: birikimTheme(Brightness.light),
      home: ChangeNotifierProvider.value(value: vm, child: const DepositFormScreen()),
    ),
  );
  return vm;
}

void main() {
  group('deposit form', () {
    test('each rule names its field', () {
      final m = _deposit();
      expect(m.validate()?.field, DepositField.bank);
      m.setBank('Akbank');
      expect(m.validate()?.field, DepositField.principal);
      m.setPrincipal('150.000');
      expect(m.validate()?.field, DepositField.rate);
      m.setRate('42');
      m.setStartDate(DateTime.utc(2026, 10, 22));
      expect(m.validate()?.field, DepositField.startDate);
      m.setStartDate(DateTime.utc(2026, 10, 21));
      m.choosePreset(null);
      expect(m.validate()?.field, DepositField.term);
    });

    testWidgets('a failed save marks the field until it is edited', (tester) async {
      await _pumpDeposit(tester);
      expect(_border(tester, 0), _c.borderInput);
      await tester.tap(find.text('Mevduatı kaydet'));
      await tester.pumpAndSettle();
      expect(_border(tester, 0), _c.negative);
      expect(_border(tester, 1), _c.borderInput);

      await tester.enterText(find.byType(TextField).at(0), 'Akbank');
      await tester.pumpAndSettle();
      expect(_border(tester, 0), isNot(_c.negative));
    });

    testWidgets('the custom term field is marked when its days are missing', (tester) async {
      final vm = await _pumpDeposit(tester);
      vm
        ..setBank('Akbank')
        ..setPrincipal('150.000')
        ..setRate('42');
      await tester.tap(find.text('Özel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mevduatı kaydet'));
      await tester.pumpAndSettle();
      expect(vm.errorField, DepositField.term);
      // Fields: bank, principal, rate, custom days, note.
      expect(_border(tester, 3), _c.negative);
    });

    testWidgets('the marked field is scrolled into view', (tester) async {
      await _pumpDeposit(tester, height: 500);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Banka')).top, lessThan(0));
      await tester.tap(find.text('Mevduatı kaydet'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Banka')).top, greaterThanOrEqualTo(0));
    });
  });

  group('S5', () {
    test('each rule names its field', () {
      final vm = TransactionFormViewModel(
        uid: 'local',
        args: const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
        repository: InMemoryPortfolioRepository(),
        existing: const [],
        marketPriceOn: (_, _) => 100,
      );
      vm.setDate(dayOnly(DateTime.now()).add(const Duration(days: 1)));
      expect(vm.validate()?.field, TxField.date);
      vm.setDate(dayOnly(DateTime.now()));
      expect(vm.validate()?.field, TxField.quantity);
      vm.setQuantity('1,5');
      expect(vm.validate()?.message, 'Çeyrek altın için miktar tam sayı olmalı.');
      expect(vm.validate()?.field, TxField.quantity);
      vm
        ..setQuantity('2')
        ..setPrice('0');
      expect(vm.validate()?.field, TxField.price);
      vm.setPrice('100');
      expect(vm.validate(), isNull);
    });

    testWidgets('overselling marks the quantity, not the price (screen 37)', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell),
      );
      await tester.enterText(find.byType(TextField).at(0), '999999');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.textContaining('satabilirsiniz'), findsOneWidget);
      expect(_border(tester, 0), _c.negative);
      expect(_border(tester, 1), isNot(_c.negative));

      await tester.enterText(find.byType(TextField).at(0), '1');
      await tester.pumpAndSettle();
      expect(_border(tester, 0), isNot(_c.negative));
    });

    testWidgets('a fraction of a whole-unit coin marks the quantity', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
      );
      await tester.enterText(find.byType(TextField).at(0), '1,5');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(find.text('Çeyrek altın için miktar tam sayı olmalı.'), findsOneWidget);
      expect(_border(tester, 0), _c.negative);
      expect(_border(tester, 1), isNot(_c.negative));
    });
  });
}
