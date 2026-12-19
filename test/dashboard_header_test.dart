import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/ui/dashboard/total_hero.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/dashboard_harness.dart';

/// The hero's three text pieces joined: "633.669" ",38" "₺".
String heroText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(TotalHero), matching: find.byType(Text)))
    .skip(1) // "Toplam birikim"
    .map((t) => t.data)
    .join(' ');

void main() {
  testWidgets('header, live status chip and unit switcher', (tester) async {
    await pumpDashboard(tester);
    expect(find.text('Birikim'), findsOneWidget);
    expect(find.text('Ayarlar'), findsOneWidget);
    expect(find.byType(StatusChip), findsOneWidget);
    expect(find.textContaining('· canlı'), findsOneWidget);
    for (final u in DisplayUnit.values) {
      expect(find.text(u.label), findsOneWidget);
    }
    expect(find.text('Toplam birikim'), findsOneWidget);
  });

  testWidgets('hero splits the total into integer, decimals and unit', (tester) async {
    final vm = await pumpDashboard(tester);
    final total = f.n2(vm.summary!.totalValue); // e.g. 633.669,38
    final comma = total.lastIndexOf(',');
    expect(heroText(tester), '${total.substring(0, comma)} ${total.substring(comma)} ₺');
  });

  testWidgets('switching unit re-expresses the total and persists it', (tester) async {
    await pumpDashboard(tester);
    await tester.tap(find.text('Gram altın'));
    await tester.pumpAndSettle();
    final prefs = Provider.of<PreferencesViewModel>(
      tester.element(find.byType(TotalHero)),
      listen: false,
    );
    expect(prefs.unit, DisplayUnit.gramGold);
    expect(heroText(tester), endsWith(' gr'));

    await tester.tap(find.text(r'$ Dolar'));
    await tester.pumpAndSettle();
    expect(heroText(tester), endsWith(r' $'));
  });

  testWidgets('a unit switch ticks, slides and counts the total up from 0.82×', (tester) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final vm = await pumpDashboard(tester);
    final usd = vm.toUnit(vm.summary!.totalValue, DisplayUnit.usd)!;
    double shown() => f.parseNumber(heroText(tester).replaceAll(' ', '').replaceAll(r'$', ''))!;

    await tester.tap(find.text(r'$ Dolar'));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    expect(shown(), closeTo(usd * 0.82, 0.01));

    await tester.pump(BirikimMotion.countUpUnit ~/ 2);
    expect(shown(), inExclusiveRange(usd * 0.82, usd));
    await tester.pump(BirikimMotion.countUpUnit ~/ 2);
    expect(shown(), closeTo(usd, 0.005));
    await tester.pumpAndSettle();
  });

  testWidgets('a failed price on a held instrument flags the chip', (tester) async {
    await pumpDashboard(tester, prices: samplePrices(failed: {'BTC', 'ETH'})); // ETH is not held
    expect(find.textContaining('1 varlığın fiyatı alınamadı'), findsOneWidget);
  });

  testWidgets('settings pill opens S6', (tester) async {
    await pumpDashboard(tester);
    await tester.tap(find.text('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('route:/settings:null'), findsOneWidget);
  });
}
