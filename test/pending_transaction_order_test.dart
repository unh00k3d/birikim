// A transaction saved offline has no server `createdAt` yet; it is still the
// newest of its day (spec §8.1, US-5.5).
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:birikim/ui/holding_detail/transaction_list.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final day = DateTime(2026, 11, 26);

PortfolioTransaction tx(
  String id, {
  DateTime? date,
  TxSide side = TxSide.buy,
  double qty = 1,
  double price = 40,
  DateTime? createdAt,
  bool pending = false,
}) => PortfolioTransaction(
  id: id,
  holdingId: 'h1',
  date: date ?? day,
  side: side,
  quantity: qty,
  price: price,
  note: id,
  createdAt: createdAt,
  pendingSync: pending,
);

void main() {
  final synced = DateTime(2026, 11, 26, 10);

  group('sortedByDate', () {
    test('a write without server time comes after the synced ones of its day', () {
      final online = tx('online', createdAt: synced);
      final offline = tx('offline', pending: true);
      final tomorrow = tx('tomorrow', date: day.add(const Duration(days: 1)), createdAt: synced);

      expect(sortedByDate([offline, tomorrow, online]).map((t) => t.id), [
        'online',
        'offline',
        'tomorrow',
      ]);
    });

    test('rows that still tie keep their order', () {
      final ids = ['a', 'b', 'c', 'd', 'e'];
      final txs = [for (final id in ids) tx(id, pending: true)];
      expect(sortedByDate(txs).map((t) => t.id), ids);
      expect(sortedByDate(txs.reversed).map((t) => t.id), ids.reversed);
    });

    test('keeps the position once the server time arrives', () {
      final online = tx('online', createdAt: synced);
      final pending = sortedByDate([tx('offline', pending: true), online]);
      final after = sortedByDate([
        tx('offline', createdAt: synced.add(const Duration(minutes: 3))),
        online,
      ]);
      expect(pending.map((t) => t.id), after.map((t) => t.id));
    });
  });

  test('a same-day sell saved offline is applied after the buy', () {
    final buy = tx('buy', qty: 2, price: 40, createdAt: synced);
    final sell = tx('sell', side: TxSide.sell, qty: 1, price: 46, pending: true);

    final r = PortfolioCalculator.evaluateMarket([sell, buy], price: 46);
    expect(r.quantity, 1);
    expect(r.averageCost, 40);
    expect(r.realised, closeTo(6, 1e-9));
    expect(PortfolioCalculator.quantityNeverNegative([sell, buy]), isTrue);
  });

  test('S5 lets a same-day sell follow a buy saved offline', () {
    final today = dayOnly(DateTime.now());
    final buy = tx('buy', date: today, qty: 2, price: 40, pending: true);
    final vm = TransactionFormViewModel(
      uid: 'u1',
      args: const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h1', side: TxSide.sell),
      repository: InMemoryPortfolioRepository(),
      existing: [buy],
      marketPriceOn: (_, _) => 46,
    )..setQuantity('1');

    expect(vm.validate(), isNull);
    expect(vm.realisedPreview, closeTo(6, 1e-9));
  });

  testWidgets('İşlemler lists the pending row first', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TransactionList(
              holding: const MarketHolding(id: 'h1', instrumentId: 'USD'),
              transactions: [
                tx('Test offline', qty: 2, pending: true),
                tx('Test online', createdAt: synced),
              ],
            ),
          ),
        ),
      ),
    );

    final offline = tester.getTopLeft(find.textContaining('Test offline')).dy;
    final online = tester.getTopLeft(find.textContaining('Test online')).dy;
    expect(offline, lessThan(online));
  });
}
