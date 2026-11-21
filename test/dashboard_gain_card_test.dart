import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/ui/dashboard/gain_card.dart';
import 'package:birikim/ui/shared/gain_text.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

Finder inCard(Finder f) => find.descendant(of: find.byType(GainCard), matching: f);

void main() {
  testWidgets('shows nominal and real returns with the insight sentence', (tester) async {
    final vm = await pumpDashboard(tester);
    final s = vm.summary!;
    expect(inCard(find.text('Nominal getiri')), findsOneWidget);
    expect(inCard(find.text('Reel getiri · TÜFE sonrası')), findsOneWidget);
    expect(inCard(find.text(f.pct(s.nominalPct))), findsOneWidget);
    expect(inCard(find.text(f.signedMoney(s.nominalGain, DisplayUnit.tryLira))), findsOneWidget);
    expect(inCard(find.text(f.pct(s.realPct))), findsOneWidget);
    expect(inCard(find.text(f.signedMoney(s.realGain, DisplayUnit.tryLira))), findsOneWidget);
    // Synthetic TÜFE is +2 %/month, so the sample's real return is negative.
    expect(s.realGain, isNegative);
    expect(inCard(find.textContaining('alım gücünüz')), findsOneWidget);
    expect(inCard(find.text(unavailableLabel)), findsNothing);
  });

  testWidgets('positive real return names the erosion and the TÜFE month', (tester) async {
    final vm = await pumpDashboard(tester, tufe: syntheticTufe(monthly: 0.002));
    expect(vm.summary!.realGain, isNot(isNegative));
    expect(inCard(find.textContaining('kadarını eritti. TÜFE: Eylül 2026.')), findsOneWidget);
  });

  testWidgets('real return unavailable shows the reason, never a number', (tester) async {
    final vm = await pumpDashboard(tester, tufe: syntheticTufe(first: '2025-01'));
    expect(vm.summary!.realGain, isNull);
    expect(inCard(find.text(unavailableLabel)), findsOneWidget);
    expect(inCard(find.textContaining('Ocak 2025 itibarıyla mevcut')), findsOneWidget);
    expect(inCard(find.textContaining('alım gücünüz')), findsNothing);
    expect(inCard(find.textContaining('eritti')), findsNothing);
    // Only the nominal cell has figures.
    expect(inCard(find.byType(GainText)), findsOneWidget);
  });

  testWidgets('amounts follow the display unit', (tester) async {
    final vm = await pumpDashboard(tester, unit: DisplayUnit.usd);
    final gain = vm.toUnit(vm.summary!.nominalGain, DisplayUnit.usd);
    expect(inCard(find.text(f.signedMoney(gain, DisplayUnit.usd))), findsOneWidget);
  });
}
