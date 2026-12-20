// Issues found on the phone with the release candidate: the gain card's
// sentence against its figures, toasts outliving their screen, the confirm
// sheet's barrier over its buttons in the accessibility tree, and chart
// edge labels that read above the data.
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/domain/services/portfolio_calculator.dart';
import 'package:birikim/ui/dashboard/gain_card.dart';
import 'package:birikim/ui/shared/birikim_toast.dart';
import 'package:birikim/ui/shared/chart_parts.dart';
import 'package:birikim/ui/shared/confirm_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _tufe = TufeSeries({'2026-07': 100, '2026-08': 101});

Future<void> _pumpGainCard(
  WidgetTester tester, {
  required double total,
  required double invested,
  required double realInvested,
}) => tester.pumpWidget(
  MaterialApp(
    theme: birikimTheme(Brightness.light),
    home: Scaffold(
      body: GainCard(
        summary: PortfolioSummary(
          totalValue: total,
          netInvested: invested,
          realNetInvested: realInvested,
          allocation: const {},
          missingPrices: const {},
        ),
        unit: DisplayUnit.tryLira,
        convert: (v, _) => v,
        tufe: _tufe,
      ),
    ),
  ),
);

void main() {
  group('gain card sentence', () {
    testWidgets('a nominal loss never reads as a nominal profit', (tester) async {
      await _pumpGainCard(tester, total: 275781.86, invested: 275866.10, realInvested: 275866.10);
      expect(find.textContaining('kârdasınız'), findsNothing);
      expect(
        find.text(
          'Nominal olarak da zarardasınız; enflasyondan sonra alım gücünüz '
          '84,24 ₺ azaldı.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a nominal gain that inflation turned into a loss keeps the design copy', (
      tester,
    ) async {
      await _pumpGainCard(tester, total: 1050, invested: 1000, realInvested: 1100);
      expect(find.textContaining('Nominal olarak kârdasınız, ama'), findsOneWidget);
      expect(find.textContaining('50,00 ₺ azaldı.'), findsOneWidget);
    });

    testWidgets('inflation that ate part of the gain is named with the TÜFE month', (tester) async {
      await _pumpGainCard(tester, total: 1100, invested: 1000, realInvested: 1010);
      expect(
        find.text('Enflasyon, nominal kazancınızın 10,00 ₺ kadarını eritti. TÜFE: Ağustos 2026.'),
        findsOneWidget,
      );
    });

    testWidgets('no sentence when inflation ate nothing that shows', (tester) async {
      // Bought after the last TÜFE month: real equals nominal.
      await _pumpGainCard(tester, total: 1001, invested: 1000, realInvested: 1000.001);
      expect(find.textContaining('eritti'), findsNothing);
      expect(find.textContaining('azaldı'), findsNothing);
      expect(find.text('Reel getiri · TÜFE sonrası'), findsOneWidget);
    });
  });

  group('toast and navigation', () {
    Future<void> pumpApp(WidgetTester tester) => tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        navigatorObservers: [ToastRouteObserver()],
        routes: {
          '/': (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.pushNamed(c, '/s5'),
              child: const Text('S5 aç'),
            ),
          ),
          '/s5': (c) => Scaffold(
            body: TextButton(
              onPressed: () {
                // As S5 does: the toast, then straight on to S3.
                showBirikimToast(c, 'İşlem silindi.');
                Navigator.pushNamedAndRemoveUntil(c, '/s3', (r) => r.isFirst);
              },
              child: const Text('Sil'),
            ),
          ),
          '/s3': (c) => Scaffold(
            body: Column(
              children: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Geri')),
                TextButton(
                  onPressed: () => showDialog<void>(
                    context: c,
                    builder: (_) => const AlertDialog(content: Text('Diyalog')),
                  ),
                  child: const Text('Diyalog aç'),
                ),
              ],
            ),
          ),
        },
      ),
    );

    testWidgets('the toast lands with its screen and ends when the user leaves it', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('S5 aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sil'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Geri'), findsOneWidget);
      expect(find.text('İşlem silindi.'), findsOneWidget);

      // A dialog over the same screen keeps it.
      await tester.tap(find.text('Diyalog aç'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('İşlem silindi.'), findsOneWidget);
      Navigator.of(tester.element(find.text('Diyalog'))).pop();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('İşlem silindi.'), findsOneWidget);

      await tester.tap(find.text('Geri'));
      await tester.pump();
      expect(find.text('İşlem silindi.'), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('confirm sheet semantics', () {
    testWidgets('no barrier node covers the sheet buttons', (tester) async {
      final semantics = tester.ensureSemantics();
      bool? confirmed;
      await tester.pumpWidget(
        MaterialApp(
          theme: birikimTheme(Brightness.light),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () async => confirmed = await showConfirmSheet(
                  c,
                  title: 'İşlem silinsin mi?',
                  body: 'Bu işlem kalıcı olarak silinir.',
                  confirmLabel: 'Sil',
                ),
                child: const Text('İşlemi sil'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('İşlemi sil'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Kapat'), findsNothing);
      expect(find.semantics.byLabel('Sil'), findsOne);
      // The scrim still closes the sheet on a tap.
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(confirmed, isFalse);

      await tester.tap(find.text('İşlemi sil'));
      await tester.pumpAndSettle();
      tester.semantics.tap(find.semantics.byLabel('Sil'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);
      semantics.dispose();
    });
  });

  group('chart scale', () {
    test('the gridlines and their labels sit on the data extremes', () {
      final scale = ChartScale.of([272400, 275866.10, 274000], height: 150);
      expect(scale.high, 275866.10); // the top label reads 275.866 ₺, not 276.073 ₺
      expect(scale.low, 272400);
      // The drawing keeps the prototype's 6 % padding and 10 dp inset.
      final range = 275866.10 - 272400;
      final padded = range * 1.12;
      expect(scale.maxY - scale.minY, closeTo(padded * 150 / 130, 1e-6));
      expect(scale.offsetOf(scale.maxY, 150), 0);
      expect(scale.offsetOf(275866.10, 150), closeTo(10 + 130 * 0.06 / 1.12, 1e-9));
    });

    test('a flat series still gets a range', () {
      final scale = ChartScale.of([500, 500], height: 150);
      expect((scale.low, scale.high), (499, 501));
      expect(scale.maxY, greaterThan(501));
    });
  });
}
