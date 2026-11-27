import 'dart:async';

import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/dashboard/holdings_section.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
import 'package:birikim/ui/shared/section_header.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

Finder inSection(Finder f) => find.descendant(of: find.byType(HoldingsSection), matching: f);

PortfolioTransaction tx(String id, String date, TxSide side, double qty, double price) =>
    PortfolioTransaction(
      id: id,
      holdingId: 'h1',
      date: DateTime.parse('${date}T00:00:00Z'),
      side: side,
      quantity: qty,
      price: price,
    );

void main() {
  testWidgets('groups in asset type order with totals', (tester) async {
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('Varlıklar'));
    final headers = tester
        .widgetList<SectionHeader>(inSection(find.byType(SectionHeader)))
        .map((h) => h.title)
        .toList();
    expect(headers, ['Altın ve madenler', 'Döviz', 'Kripto', 'Vadeli mevduat', 'TL nakit']);
    final gold = tester.widget<SectionHeader>(inSection(find.byType(SectionHeader)).first);
    expect(gold.trailing, '159.030,00 ₺');
  });

  testWidgets('rows show quantity, average cost, value and gain', (tester) async {
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('Çeyrek altın'));
    expect(find.text('6 adet · ort. 6.793,33 ₺'), findsOneWidget);
    expect(find.text('62.880,00 ₺'), findsOneWidget);
    expect(find.text('+54,3 %'), findsOneWidget);

    await scrollTo(tester, find.text('Bitcoin'));
    expect(find.text('0,015 BTC · ort. 3.610.000,00 ₺'), findsOneWidget);

    await scrollTo(tester, find.text('Akbank mevduat'));
    expect(find.textContaining(RegExp(r'^%42,0 · (\d+ gün kaldı|Vadesi doldu)$')), findsOneWidget);

    await scrollTo(tester, find.text('Türk lirası'));
    expect(find.text('25.000,00 ₺ · ort. 1,00 ₺'), findsOneWidget);
    expect(find.text('+0,0 %'), findsOneWidget);
    expect(inSection(find.byType(BirikimListRow)), findsNWidgets(6));
  });

  testWidgets('values follow the display unit', (tester) async {
    await pumpDashboard(tester, unit: DisplayUnit.gramGold);
    await scrollTo(tester, find.text('Çeyrek altın'));
    expect(find.text(f.money(62880 / 6410, DisplayUnit.gramGold)), findsOneWidget);
    // Average cost stays in ₺.
    expect(find.text('6 adet · ort. 6.793,33 ₺'), findsOneWidget);
  });

  testWidgets('tapping a row opens the holding', (tester) async {
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('ABD doları'));
    await tester.tap(find.text('ABD doları'));
    await tester.pumpAndSettle();
    expect(find.text('route:/holding:h3'), findsOneWidget);
  });

  testWidgets('a sold-out holding shows its realised gain', (tester) async {
    await pumpDashboard(
      tester,
      holdings: const [MarketHolding(id: 'h1', instrumentId: 'USD')],
      transactions: [
        tx('t1', '2025-01-02', TxSide.buy, 100, 35),
        tx('t2', '2025-06-02', TxSide.sell, 100, 40),
      ],
    );
    await scrollTo(tester, find.text('ABD doları'));
    expect(find.text('Kalmadı · gerçekleşen +500,00 ₺'), findsOneWidget);
    expect(inSection(find.textContaining('%')), findsNothing);
  });

  testWidgets('a failed price flags only that holding', (tester) async {
    await pumpDashboard(
      tester,
      prices: samplePrices(failed: {'BTC'}, lastKnownAt: {'BTC': DateTime(2026, 10, 20, 18, 40)}),
    );
    await scrollTo(tester, find.text('Bitcoin'));
    expect(find.text('Fiyat alınamadı · son fiyat 20.10.2026 18:40'), findsOneWidget);
    expect(find.textContaining('Fiyat alınamadı'), findsOneWidget);
  });

  testWidgets('holdings waiting for their first live price are not flagged', (tester) async {
    // Live prices on a fresh install: no cache yet, the first fetch still running.
    final repo = FakePriceRepository(samplePrices(), cached: PriceSnapshot.empty)
      ..pending = Completer();
    await pumpDashboard(tester, priceRepository: repo, settle: false);
    // No pumpAndSettle while ↻ spins.
    await tester.scrollUntilVisible(
      find.text('Bitcoin'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    expect(find.textContaining('Fiyat alınamadı'), findsNothing);

    repo.pending!.complete(samplePrices());
    await tester.pumpAndSettle();
    expect(find.text('77.250,00 ₺'), findsWidgets);
    expect(find.textContaining('Fiyat alınamadı'), findsNothing);
  });
}
