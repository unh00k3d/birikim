// S3 "Fiyat geçmişi" (US-3.2).
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/ui/holding_detail/price_history_card.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/holding_detail_harness.dart';

Finder inCard(Finder f) => find.descendant(of: find.byType(PriceHistoryCard), matching: f);

/// Daily prices from 01.01.2025 to yesterday, rising 5 ₺ a day.
Map<String, double> _daily(double from) {
  final out = <String, double>{};
  final today = dayOnly(DateTime.now());
  var p = from;
  for (var d = DateTime.utc(2025); d.isBefore(today); d = d.add(const Duration(days: 1))) {
    out[isoDay(d)] = p += 5;
  }
  return out;
}

List<LineChartBarData> _bars(WidgetTester tester) =>
    tester.widget<LineChart>(inCard(find.byType(LineChart))).data.lineBarsData;

void main() {
  testWidgets('the price line with the design\'s title, legend and ranges', (tester) async {
    await pumpHoldingDetail(tester, 'h1', histories: {'ceyrek': _daily(5000)});
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    expect(inCard(find.text('Fiyat geçmişi')), findsOneWidget);
    expect(inCard(find.text('birim fiyat, ₺')), findsOneWidget);
    expect(inCard(find.text('Alış')), findsOneWidget);
    expect(inCard(find.text('Satış')), findsOneWidget);
    for (final r in ['1A', '3A', '6A', '1Y', 'Tümü']) {
      expect(inCard(find.text(r)), findsOneWidget);
    }
    // 1Y: both buys are older, so only the line; it ends at today's price.
    final bars = _bars(tester);
    expect(bars, hasLength(1));
    expect(bars.single.spots.last.y, 10480);
  });

  testWidgets('Tümü marks the buys at their date and price', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h1', histories: {'ceyrek': _daily(5000)});
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    await tester.tap(inCard(find.text('Tümü')));
    await tester.pumpAndSettle();
    final bars = _bars(tester);
    expect(bars, hasLength(2));
    expect(bars[1].spots.map((s) => s.y), [5650, 9080]);
    expect(find.bySemanticsLabel(RegExp(r'2 alış$')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a sell is marked too', (tester) async {
    // The sample's dollars: two buys and a sell.
    await pumpHoldingDetail(tester, 'h3', histories: {'USD': _daily(30)});
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    await tester.tap(inCard(find.text('Tümü')));
    await tester.pumpAndSettle();
    // The first buy (01.06.2024) predates the stored history.
    expect(_bars(tester).map((b) => b.spots.length), [isPositive, 1, 1]);
  });

  testWidgets('the S3 range is its own and not remembered', (tester) async {
    await pumpHoldingDetail(tester, 'h1', histories: {'ceyrek': _daily(5000)});
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    await tester.tap(inCard(find.text('3A')));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('chartRange'), isNull);
    final first = _bars(tester).first.spots;
    expect(first.last.x - first.first.x, 90);
  });

  testWidgets('no card without stored prices, for TL cash or a deposit', (tester) async {
    await pumpHoldingDetail(tester, 'h1');
    expect(find.byType(PriceHistoryCard), findsNothing);

    await pumpHoldingDetail(tester, 'h6', histories: {'TRY': _daily(1)});
    expect(find.byType(PriceHistoryCard), findsNothing);

    await pumpHoldingDetail(tester, 'h5', histories: {'deposit': _daily(1)});
    expect(find.byType(PriceHistoryCard), findsNothing);
  });

  testWidgets('renders in the dark theme', (tester) async {
    await pumpHoldingDetail(
      tester,
      'h1',
      histories: {'ceyrek': _daily(5000)},
      brightness: Brightness.dark,
    );
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    expect(tester.takeException(), isNull);
    expect(inCard(find.byType(LineChart)), findsOneWidget);
  });

  testWidgets('a new range crossfades the price line', (tester) async {
    await pumpHoldingDetail(tester, 'h1', histories: {'ceyrek': _daily(5000)});
    await scrollDetailTo(tester, find.byType(PriceHistoryCard));
    await tester.tap(inCard(find.text('3A')));
    await tester.pump();
    await tester.pump(BirikimMotion.chart ~/ 2);
    expect(inCard(find.byType(LineChart)), findsNWidgets(2));
    await tester.pumpAndSettle();
    expect(inCard(find.byType(LineChart)), findsOneWidget);
  });
}
