// S2 "Zaman içinde değer" (US-2.6).
import 'dart:async';
import 'dart:math' as math;

import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/dashboard/value_chart_card.dart';
import 'package:birikim/ui/shared/chart_parts.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';

Finder inCard(Finder f) => find.descendant(of: find.byType(ValueChartCard), matching: f);

Rect _button(WidgetTester tester, String label) => tester.getRect(
  find.ancestor(of: inCard(find.text(label)), matching: find.byType(DecoratedBox)).first,
);

PreferencesViewModel _prefs(WidgetTester tester) =>
    Provider.of<PreferencesViewModel>(tester.element(find.byType(ValueChartCard)), listen: false);

/// Scrolls the chart's [label] button to the middle of the screen.
Future<void> _centre(WidgetTester tester, String label) async {
  await scrollTo(tester, find.byType(ValueChartCard));
  Scrollable.ensureVisible(tester.element(inCard(find.text(label))), alignment: 0.5);
  await tester.pumpAndSettle();
}

DateTime get _today => dayOnly(DateTime.now());

void main() {
  testWidgets('shows the value and net invested lines with the design\'s parts', (tester) async {
    await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    expect(inCard(find.text('Zaman içinde değer')), findsOneWidget);
    expect(inCard(find.text('Nominal')), findsOneWidget);
    expect(inCard(find.text('Reel')), findsOneWidget);
    expect(inCard(find.text('Değer')), findsOneWidget);
    expect(inCard(find.text('Net yatırılan')), findsOneWidget);
    expect(inCard(find.text('Bugün')), findsOneWidget);
    for (final r in ['1A', '3A', '6A', '1Y', 'Tümü']) {
      expect(inCard(find.text(r)), findsOneWidget);
    }
    // 1Y by default: starts a year back.
    expect(inCard(find.text(f.date(_today.subtract(const Duration(days: 365))))), findsOneWidget);
    final chart = tester.widget<LineChart>(inCard(find.byType(LineChart)));
    expect(chart.data.lineBarsData, hasLength(2));
    expect(chart.data.lineBarsData.first.dashArray, [4, 4]);
    expect(inCard(find.textContaining('enflasyon verisi eksik')), findsNothing);
  });

  testWidgets('the last point is today\'s total', (tester) async {
    final vm = await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    final value = tester.widget<LineChart>(inCard(find.byType(LineChart))).data.lineBarsData.last;
    expect(value.spots.last.y, closeTo(vm.summary!.totalValue, 1e-6));
  });

  testWidgets('a range is chosen, persisted and changes the start date', (tester) async {
    await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    await tester.tap(inCard(find.text('1A')));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartRange, '1A');
    expect((await SharedPreferences.getInstance()).getString('chartRange'), '1A');
    expect(inCard(find.text(f.date(_today.subtract(const Duration(days: 30))))), findsOneWidget);

    await tester.tap(inCard(find.text('Tümü')));
    await tester.pumpAndSettle();
    // The sample's first cash flow.
    expect(inCard(find.text('01.06.2024')), findsOneWidget);
  });

  testWidgets('Reel restates both lines and is persisted', (tester) async {
    final vm = await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    LineChartBarData net() =>
        tester.widget<LineChart>(inCard(find.byType(LineChart))).data.lineBarsData.first;
    final nominalNet = net().spots.last.y;

    await tester.tap(inCard(find.text('Reel')));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartReal, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('chartReal'), isTrue);
    // Today's net invested in today's money is the gain card's real figure.
    expect(net().spots.last.y, closeTo(vm.summary!.realNetInvested!, 1e-6));
    expect(net().spots.last.y, greaterThan(nominalNet));
  });

  testWidgets('Reel without TÜFE coverage shows nominal with the caption', (tester) async {
    await pumpDashboard(tester, tufe: syntheticTufe(first: '2025-01'));
    await scrollTo(tester, find.byType(ValueChartCard));
    await tester.tap(inCard(find.text('Reel')));
    await tester.pumpAndSettle();
    expect(
      inCard(find.text('Reel grafik için enflasyon verisi eksik; nominal gösteriliyor.')),
      findsOneWidget,
    );
  });

  testWidgets('no chart on the empty dashboard', (tester) async {
    await pumpDashboard(tester, holdings: const [], transactions: const []);
    expect(find.byType(ValueChartCard), findsNothing);
  });

  testWidgets('no chart while everything was bought today (one day to draw)', (tester) async {
    await pumpDashboard(
      tester,
      transactions: [
        PortfolioTransaction(
          id: 'x',
          holdingId: 'h3',
          date: _today,
          side: TxSide.buy,
          quantity: 10,
          price: 46,
        ),
      ],
      holdings: const [MarketHolding(id: 'h3', instrumentId: 'USD')],
    );
    expect(find.byType(ValueChartCard), findsNothing);
  });

  testWidgets('range buttons and the mode toggle take taps over 48 dp', (tester) async {
    await pumpDashboard(tester);
    await _centre(tester, '6A');

    final r = _button(tester, '6A');
    expect(r.height, 32);
    await tester.tapAt(r.bottomCenter + const Offset(0, 7.5));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartRange, '6A');
    await tester.tapAt(_button(tester, '3A').topCenter - const Offset(0, 7.5));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartRange, '3A');

    await _centre(tester, 'Reel');
    final reel = _button(tester, 'Reel');
    expect(reel.height, 26);
    await tester.tapAt(reel.topCenter - const Offset(0, 10.5));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartReal, isTrue);
    await tester.tapAt(_button(tester, 'Nominal').bottomCenter + const Offset(0, 10.5));
    await tester.pumpAndSettle();
    expect(_prefs(tester).chartReal, isFalse);
  });

  testWidgets('screen readers get the figures and the selected choices', (tester) async {
    final handle = tester.ensureSemantics();
    final vm = await pumpDashboard(tester);
    await scrollTo(tester, find.byType(ValueChartCard));
    final total = f.money(vm.summary!.totalValue, DisplayUnit.tryLira);
    expect(find.bySemanticsLabel(RegExp('bugün ${RegExp.escape(total)}')), findsOneWidget);
    expect(
      tester.getSemantics(inCard(find.text('1Y'))),
      matchesSemantics(
        label: '1 yıl',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(inCard(find.text('Zaman içinde değer'))),
      matchesSemantics(label: 'Zaman içinde değer', isHeader: true),
    );
    handle.dispose();
  });

  group('motion (handoff: chart range / mode)', () {
    Iterable<FadeTransition> fades(WidgetTester tester) => tester.widgetList<FadeTransition>(
      find.descendant(
        of: inCard(find.byType(ChartCrossfade)),
        matching: find.byType(FadeTransition),
      ),
    );
    double dotTop(WidgetTester tester) =>
        tester.getRect(inCard(find.byType(ChartEndDot))).center.dy;

    testWidgets('a new range crossfades the path over 200 ms', (tester) async {
      await pumpDashboard(tester);
      await scrollTo(tester, find.byType(ValueChartCard));
      expect(inCard(find.byType(LineChart)), findsOneWidget);

      await tester.tap(inCard(find.text('1A')));
      await tester.pump();
      await tester.pump(BirikimMotion.chart ~/ 2);
      // Old and new paths both drawn, one fading out as the other fades in.
      expect(inCard(find.byType(LineChart)), findsNWidgets(2));
      final opacities = [for (final t in fades(tester)) t.opacity.value];
      expect(opacities, [closeTo(0.5, 0.01), closeTo(0.5, 0.01)]);

      await tester.pump(BirikimMotion.chart ~/ 2);
      expect([for (final t in fades(tester)) t.opacity.value], [0, 1]);
      await tester.pump(const Duration(milliseconds: 16)); // the old path is dropped
      expect(inCard(find.byType(LineChart)), findsOneWidget);
    });

    testWidgets('the end dot glides to the new last point', (tester) async {
      await pumpDashboard(tester);
      await scrollTo(tester, find.byType(ValueChartCard));
      final before = dotTop(tester);

      await tester.tap(inCard(find.text('Reel')));
      await tester.pumpAndSettle();
      final after = dotTop(tester);
      expect(after, isNot(closeTo(before, 0.5)));

      await tester.tap(inCard(find.text('Nominal')));
      await tester.pump();
      await tester.pump(BirikimMotion.chart ~/ 2);
      final mid = dotTop(tester);
      expect(mid, inExclusiveRange(math.min(before, after), math.max(before, after)));
      await tester.pumpAndSettle();
      expect(dotTop(tester), closeTo(before, 0.01));
    });

    testWidgets('the dot sits on the last point of the value line', (tester) async {
      await pumpDashboard(tester);
      await scrollTo(tester, find.byType(ValueChartCard));
      final chart = tester.getRect(inCard(find.byType(LineChart)));
      final data = tester.widget<LineChart>(inCard(find.byType(LineChart))).data;
      final last = data.lineBarsData.last.spots.last.y;
      final y = chart.top + (data.maxY - last) / (data.maxY - data.minY) * chart.height;
      final dot = tester.getRect(inCard(find.byType(ChartEndDot)));
      expect(dot.center.dy, closeTo(y, 0.01));
      expect(dot.center.dx, closeTo(chart.right, 0.01));
      expect(dot.size, const Size.square(12));
    });

    testWidgets('new prices that change nothing do not fade the chart', (tester) async {
      final vm = await pumpDashboard(tester);
      await scrollTo(tester, find.byType(ValueChartCard));
      unawaited(vm.refreshPrices());
      for (var i = 0; i < 4; i++) {
        await tester.pump(BirikimMotion.chart ~/ 4);
        expect(inCard(find.byType(LineChart)), findsOneWidget);
      }
      await tester.pumpAndSettle();
    });
  });
}
