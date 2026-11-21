// The S2 dashboard in each of its states (spec S2 "States"), in both themes:
// empty portfolio, the design's sample portfolio, real return unavailable
// and one price failed.
import 'package:birikim/ui/dashboard/allocation_section.dart';
import 'package:birikim/ui/dashboard/empty_dashboard.dart';
import 'package:birikim/ui/dashboard/gain_card.dart';
import 'package:birikim/ui/dashboard/holdings_section.dart';
import 'package:birikim/ui/dashboard/total_hero.dart';
import 'package:birikim/ui/shared/gain_text.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

void main() {
  for (final brightness in Brightness.values) {
    group('dashboard (${brightness.name})', () {
      testWidgets('empty: invitation only, no figures and no add button', (tester) async {
        await pumpDashboard(
          tester,
          holdings: const [],
          transactions: const [],
          brightness: brightness,
        );
        expect(find.byType(EmptyDashboard), findsOneWidget);
        expect(find.text('İlk varlığınızı ekleyin'), findsOneWidget);
        expect(find.byType(TotalHero), findsNothing);
        expect(find.byType(GainCard), findsNothing);
        expect(find.byType(AllocationSection), findsNothing);
        expect(find.byType(HoldingsSection), findsNothing);
        expect(find.byType(AddHoldingFab), findsNothing);
        expect(find.textContaining(RegExp(r'\d ₺')), findsNothing); // no amounts
        expect(tester.takeException(), isNull);
      });

      testWidgets('sample portfolio: every section and the add button', (tester) async {
        await pumpDashboard(tester, brightness: brightness);
        expect(find.byType(EmptyDashboard), findsNothing);
        expect(find.textContaining('· canlı'), findsOneWidget);
        expect(find.byType(TotalHero), findsOneWidget);
        expect(find.byType(GainCard), findsOneWidget);
        expect(find.text(unavailableLabel), findsNothing);
        expect(find.byType(AddHoldingFab), findsOneWidget);

        await scrollTo(tester, find.byType(AllocationSection));
        await scrollTo(tester, find.text('Türk lirası'));
        for (final name in [
          'Çeyrek altın',
          'Gram altın',
          'ABD doları',
          'Bitcoin',
          'Akbank mevduat',
          'Türk lirası',
        ]) {
          expect(find.text(name), findsOneWidget);
        }
        expect(find.textContaining('Fiyat alınamadı'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('real return unavailable: reason instead of a real figure', (tester) async {
        // TÜFE starts in 2025, after the sample's first purchases (2024).
        await pumpDashboard(
          tester,
          tufe: syntheticTufe(first: '2025-01'),
          brightness: brightness,
        );
        final card = find.byType(GainCard);
        Finder inCard(Finder f) => find.descendant(of: card, matching: f);
        expect(inCard(find.text(unavailableLabel)), findsOneWidget);
        expect(inCard(find.textContaining('Ocak 2025 itibarıyla mevcut')), findsOneWidget);
        expect(inCard(find.byType(GainText)), findsOneWidget); // nominal only
        expect(inCard(find.textContaining('eritti')), findsNothing);
        expect(inCard(find.textContaining('alım gücünüz')), findsNothing);
        // The rest of the dashboard is unaffected.
        await scrollTo(tester, find.byType(AllocationSection));
        await scrollTo(tester, find.text('Türk lirası'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('one price failed: chip and that holding flagged', (tester) async {
        await pumpDashboard(
          tester,
          prices: samplePrices(
            failed: {'BTC'},
            lastKnownAt: {'BTC': DateTime(2026, 10, 20, 18, 40)},
          ),
          brightness: brightness,
        );
        final chip = tester.widget<StatusChip>(find.byType(StatusChip));
        expect(chip.status, PriceStatus.failed);
        expect(find.textContaining('1 varlığın fiyatı alınamadı'), findsOneWidget);

        await scrollTo(tester, find.text('Türk lirası'));
        expect(find.text('Fiyat alınamadı · son fiyat 20.10.2026 18:40'), findsOneWidget);
        expect(find.textContaining('Fiyat alınamadı'), findsOneWidget);
        // Valued at the last known price, so the totals still include it.
        expect(find.text('77.250,00 ₺'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
