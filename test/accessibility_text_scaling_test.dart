// Screen reader labels and large text on the stage 5–6 screens, and the
// small figures that read wrong (a tiny loss, a tiny share).
import 'package:birikim/core/format/tr_format.dart' show minus, nbsp;
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/auth/auth_screen.dart';
import 'package:birikim/ui/auth/auth_view_model.dart';
import 'package:birikim/ui/dashboard/allocation_section.dart';
import 'package:birikim/ui/dashboard/gain_card.dart';
import 'package:birikim/ui/dashboard/value_chart_card.dart';
import 'package:birikim/ui/holding_detail/price_history_card.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/dashboard_harness.dart';
import 'support/fake_auth.dart';
import 'support/holding_detail_harness.dart';
import 'support/transaction_form_harness.dart';

/// 1.000 $ bought a little above today's 46,85 ₺ (a 5 ₺ loss on 46.855 ₺)
/// and 10 ₺ cash: both round to zero as a percent.
final _tiny = [
  const MarketHolding(id: 'u', instrumentId: 'USD'),
  const MarketHolding(id: 'c', instrumentId: 'TRY'),
];
final _tinyTx = [
  PortfolioTransaction(
    id: 't1',
    holdingId: 'u',
    date: parseDay('2026-10-01'),
    side: TxSide.buy,
    quantity: 1000,
    price: 46.855,
    createdAt: DateTime.utc(2026, 10, 1),
  ),
  PortfolioTransaction(
    id: 't2',
    holdingId: 'c',
    date: parseDay('2026-10-01'),
    side: TxSide.buy,
    quantity: 10,
    price: 1,
    createdAt: DateTime.utc(2026, 10, 1, 1),
  ),
];

void _largeText(WidgetTester tester) {
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  group('tiny figures', () {
    testWidgets('a tiny loss reads −0,0 % in the loss colour on the gain card', (tester) async {
      await pumpDashboard(tester, holdings: _tiny, transactions: _tinyTx);
      final pct = find.descendant(
        of: find.byType(GainCard),
        matching: find.text('${minus}0,0$nbsp%'),
      );
      expect(pct, findsWidgets);
      expect(tester.widget<Text>(pct.first).style!.color, BirikimColors.light.negative);
      expect(find.text('+0,0$nbsp%'), findsNothing);
    });

    testWidgets('the holding row of a tiny loss reads −0,0 %', (tester) async {
      await pumpDashboard(tester, holdings: _tiny, transactions: _tinyTx);
      await scrollTo(tester, find.text('ABD doları'));
      expect(find.text('${minus}0,0$nbsp%'), findsWidgets);
    });

    testWidgets('a holding too small to show a share reads <0,1 %', (tester) async {
      await pumpDashboard(tester, holdings: _tiny, transactions: _tinyTx);
      await scrollTo(tester, find.byType(AllocationSection));
      expect(
        find.descendant(of: find.byType(AllocationSection), matching: find.text('<0,1$nbsp%')),
        findsOneWidget,
      );
      expect(find.text('0,0$nbsp%'), findsNothing);
    });

    testWidgets('S3 header and stat note sign a tiny loss', (tester) async {
      await pumpHoldingDetail(tester, 'u', holdings: _tiny, transactions: _tinyTx);
      expect(find.textContaining('(${minus}0,0$nbsp%)'), findsOneWidget);
      expect(find.text('${minus}0,0$nbsp%'), findsOneWidget); // Gerçekleşmemiş note
    });
  });

  group('screen readers', () {
    testWidgets('S3 does not read the unit caption on its own', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHoldingDetail(tester, 'h1');
      expect(find.text('₺'), findsOneWidget);
      expect(find.bySemanticsLabel('₺'), findsNothing);
      handle.dispose();
    });

    testWidgets('chart ranges are spoken as months and a year', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDashboard(tester);
      await scrollTo(tester, find.byType(ValueChartCard));
      for (final label in ['1 ay', '3 ay', '6 ay', '1 yıl', 'Tümü']) {
        expect(
          find.descendant(of: find.byType(ValueChartCard), matching: find.bySemanticsLabel(label)),
          findsOneWidget,
          reason: label,
        );
      }
      handle.dispose();
    });
  });

  group('large text', () {
    testWidgets('the back arrow keeps its size and stays level with the title', (tester) async {
      _largeText(tester);
      await pumpHoldingDetail(tester, 'h1');
      final arrow0 = tester.widget<Text>(find.text('←'));
      expect(arrow0.textScaler, TextScaler.noScaling);
      // Fits its 44 dp button, as at normal size.
      expect(tester.getSize(find.text('←')).height, lessThan(44));
      final arrow = tester.getCenter(find.text('←')).dy;
      final title = tester.getCenter(find.text('Altın ve madenler')).dy;
      expect((arrow - title).abs(), lessThan(4));
    });

    testWidgets('S5 puts the total under "Toplam" at full size', (tester) async {
      _largeText(tester);
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6'),
        size: const Size(360, 1600),
      );
      final label = tester.getRect(find.text('Toplam'));
      final figure = find.byWidgetPredicate(
        (w) => w is Text && w.style?.fontFamily == BirikimFonts.display,
      );
      final rect = tester.getRect(figure.last);
      expect(rect.top, greaterThanOrEqualTo(label.bottom));
      // Not scaled down: 26 sp at 2x is 52 dp of font size.
      expect(tester.widget<Text>(figure.last).style!.fontSize, 26);
      expect(rect.height, greaterThan(52));
    });

    testWidgets('the value chart puts Nominal | Reel under its title', (tester) async {
      _largeText(tester);
      await pumpDashboard(tester);
      await scrollTo(tester, find.text('Nominal'));
      // Bring the card down from the top edge, so the band above is on screen.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 200));
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('Zaman içinde değer'));
      expect(tester.getRect(find.text('Nominal')).top, greaterThanOrEqualTo(title.bottom));
      // The toggle still takes a tap just above its track.
      final reel = find
          .ancestor(of: find.text('Reel'), matching: find.byType(GestureDetector))
          .first;
      await tester.tapAt(tester.getRect(reel).topCenter - const Offset(0, 9));
      await tester.pumpAndSettle();
      final prefs = tester.element(find.byType(ValueChartCard)).read<PreferencesViewModel>();
      expect(prefs.chartReal, isTrue);
    });

    testWidgets('the price history puts its unit note under the title', (tester) async {
      _largeText(tester);
      await pumpHoldingDetail(
        tester,
        'h1',
        histories: {
          'ceyrek': {'2026-09-01': 9800, '2026-10-01': 10100, '2026-10-20': 10480},
        },
      );
      await scrollDetailTo(tester, find.byType(PriceHistoryCard));
      final title = tester.getRect(find.text('Fiyat geçmişi'));
      expect(tester.getRect(find.text('birim fiyat, ₺')).top, greaterThanOrEqualTo(title.bottom));
    });

    testWidgets('S1 marks keep their size inside their circles', (tester) async {
      _largeText(tester);
      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => AuthViewModel(FakeAuthRepository()),
          child: MaterialApp(
            theme: birikimTheme(Brightness.light),
            home: const AuthScreen(google: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final mark in ['B', 'G']) {
        final text = tester.getSize(find.text(mark));
        final circle = tester.getSize(
          find.ancestor(of: find.text(mark), matching: find.byType(Container)).first,
        );
        expect(text.height, lessThanOrEqualTo(circle.height), reason: mark);
      }
    });
  });
}
