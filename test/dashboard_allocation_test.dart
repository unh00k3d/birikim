import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/dashboard/allocation_section.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

Finder inSection(Finder f) => find.descendant(of: find.byType(AllocationSection), matching: f);

void main() {
  testWidgets('one legend row per asset type, with amount and share', (tester) async {
    final vm = await pumpDashboard(tester);
    await scrollTo(tester, find.byType(AllocationSection));
    expect(inSection(find.text('Dağılım')), findsOneWidget);
    // The sample holds no funds or stocks, so five types.
    expect(
      inSection(find.byType(BirikimLegendRow)),
      findsNWidgets(vm.summary!.allocationSlices.length),
    );
    expect(vm.summary!.allocationSlices, hasLength(5));
    for (final s in vm.summary!.allocationSlices) {
      expect(inSection(find.text(s.type.shortLabel)), findsOneWidget);
      expect(inSection(find.text(f.share(s.share))), findsOneWidget);
    }
    // Per type, not per holding: çeyrek + gram.
    expect(inSection(find.text('62.880,00 ₺')), findsNothing);
    expect(inSection(find.text('159.030,00 ₺')), findsOneWidget);
  });

  testWidgets('amounts follow the display unit', (tester) async {
    await pumpDashboard(tester, unit: DisplayUnit.usd);
    await scrollTo(tester, find.byType(AllocationSection));
    // 77.250 ₺ of BTC at 46,85 ₺/$.
    expect(inSection(find.text(f.money(77250 / 46.85, DisplayUnit.usd))), findsOneWidget);
  });

  testWidgets('a single holding fills the bar', (tester) async {
    await pumpDashboard(
      tester,
      holdings: const [MarketHolding(id: 'h1', instrumentId: 'ceyrek')],
      transactions: [
        PortfolioTransaction(
          id: 't1',
          holdingId: 'h1',
          date: DateTime.utc(2025, 3, 12),
          side: TxSide.buy,
          quantity: 4,
          price: 5650,
        ),
      ],
    );
    await scrollTo(tester, find.byType(AllocationSection));
    expect(inSection(find.text('Altın')), findsOneWidget);
    expect(inSection(find.text('100,0 %')), findsOneWidget);
  });
}
