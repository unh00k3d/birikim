// Reduced motion (US-7.3): with the system's "remove animations" setting on
// (MediaQuery.disableAnimations), numbers jump straight to the new value,
// the thumb, chip and charts change at once, and nothing shakes or scales.
import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/dashboard/total_hero.dart';
import 'package:birikim/ui/dashboard/value_chart_card.dart';
import 'package:birikim/ui/shared/birikim_button.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';
import 'support/haptics.dart';
import 'support/holding_detail_harness.dart';

/// Turns on the device setting for this test, the way Android reports it.
void reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
    disableAnimations: true,
  );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

String heroText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(TotalHero), matching: find.byType(Text)))
    .skip(1) // "Toplam birikim"
    .map((t) => t.data)
    .join();

void main() {
  testWidgets('a unit switch shows the new total and thumb at once, still with a tick', (
    tester,
  ) async {
    reduceMotion(tester);
    final haptics = recordHaptics(tester);
    final vm = await pumpDashboard(tester);
    final thumb = find
        .descendant(of: find.byType(AnimatedAlign).first, matching: find.byType(AnimatedContainer))
        .first;
    final before = tester.getRect(thumb);

    await tester.tap(find.text(r'$ Dolar'));
    await tester.pump();
    final usd = vm.toUnit(vm.summary!.totalValue, DisplayUnit.usd)!;
    expect(heroText(tester), '${f.n2(usd)}\$');
    expect(tester.getRect(thumb).left, greaterThan(before.left));
    expect(tester.hasRunningAnimations, isFalse);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('a new chart range is drawn at once', (tester) async {
    reduceMotion(tester);
    await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    final chart = find.descendant(
      of: find.byType(ValueChartCard),
      matching: find.byType(LineChart),
    );

    await tester.tap(find.descendant(of: find.byType(ValueChartCard), matching: find.text('1A')));
    await tester.pump();
    expect(chart, findsOneWidget);
    expect(tester.widget<LineChart>(chart).data.lineBarsData.first.spots.last.x, 30);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the status chip changes colour at once', (tester) async {
    reduceMotion(tester);
    final connectivity = FakeConnectivity();
    await pumpDashboard(tester, connectivity: connectivity);
    connectivity.change(offline: true);
    await tester.pump();
    await tester.pump();
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, PriceStatus.offline);
    final box = tester.widget<AnimatedContainer>(
      find.descendant(of: find.byType(StatusChip), matching: find.byType(AnimatedContainer)).first,
    );
    expect(box.duration, Duration.zero);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('buttons do not scale when pressed', (tester) async {
    reduceMotion(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: BirikimButton(label: 'Kaydet', onPressed: () {}),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(tester.getCenter(find.text('Kaydet')));
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).duration, Duration.zero);
    expect(tester.hasRunningAnimations, isFalse);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('a synced row drops its pending mark at once', (tester) async {
    reduceMotion(tester);
    final pending = PortfolioTransaction(
      id: 'p',
      holdingId: 'h1',
      date: DateTime.utc(2026, 1, 5),
      side: TxSide.buy,
      quantity: 1,
      price: 9000,
      pendingSync: true,
    );
    final h = await pumpHoldingDetail(tester, 'h1', transactions: [pending]);
    await scrollDetailTo(tester, find.text('Senkronizasyon bekliyor'));
    await h.repository.updateTransaction(
      'local',
      PortfolioTransaction(
        id: 'p',
        holdingId: 'h1',
        date: pending.date,
        side: pending.side,
        quantity: pending.quantity,
        price: pending.price,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Senkronizasyon bekliyor'), findsNothing);
  });
}
