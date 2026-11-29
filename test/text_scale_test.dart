// Every screen lays out without overflow when the user enlarges text to
// 130 % and 200 % (Android font size / accessibility.md), measured with the
// app's real fonts on a 411 dp wide phone.
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/confirm_sheet.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';
import 'support/real_fonts.dart';
import 'support/transaction_form_harness.dart' show pumpTransactionForm;

const _width = 411.0;

/// A phone [height] dp tall (tall enough to lay out a whole screen), with
/// text at [scale].
void _phone(WidgetTester tester, double scale, {double height = 2400}) {
  tester.view
    ..physicalSize = Size(_width, height)
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Re-lays out the current screen as a 411 dp phone with text at [scale].
Future<void> _relayout(WidgetTester tester, double scale, {double height = 2400}) async {
  _phone(tester, scale, height: height);
  await tester.pumpAndSettle();
}

Future<void> _pumpS4(WidgetTester tester, String route) async {
  final portfolio = PortfolioViewModel(
    uid: 'local',
    portfolio: InMemoryPortfolioRepository(
      holdings: sampleHoldings,
      transactions: sampleTransactions,
    ),
    prices: FakePriceRepository(samplePrices(failed: {'gram'})),
    inflation: FakeInflationRepository(syntheticTufe()),
    connectivity: FakeConnectivity(),
  );
  addTearDown(portfolio.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: portfolio,
      child: MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: const Scaffold(body: Text('Ana sayfa')),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (c) => s.name == Routes.addHolding
              ? ChangeNotifierProvider(
                  create: (_) => AddHoldingViewModel(portfolio: c.read<PortfolioViewModel>()),
                  child: const AddHoldingScreen(),
                )
              : ChangeNotifierProvider(
                  create: (_) => DepositFormViewModel(
                    uid: 'local',
                    repository: InMemoryPortfolioRepository(),
                    today: DateTime.utc(2026, 10, 21),
                  ),
                  child: const DepositFormScreen(),
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  for (final scale in [1.3, 2.0]) {
    group('at ${scale}x text', () {
      testWidgets('dashboard', (tester) async {
        _phone(tester, scale, height: 4000);
        await pumpDashboard(
          tester,
          prices: samplePrices(
            failed: {'BTC'},
            lastKnownAt: {'BTC': DateTime(2026, 10, 20, 18, 40)},
          ),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('empty dashboard', (tester) async {
        _phone(tester, scale);
        await pumpDashboard(tester, holdings: const [], transactions: const []);
        expect(tester.takeException(), isNull);
      });

      for (final id in ['h1', 'h3', 'h4', 'h5', 'h6']) {
        testWidgets('S3 $id', (tester) async {
          await pumpHoldingDetail(tester, id, size: const Size(_width, 3000));
          await _relayout(tester, scale, height: 3000);
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('S4 steps', (tester) async {
        _phone(tester, scale);
        await _pumpS4(tester, Routes.addHolding);
        for (final type in ['Altın ve madenler', 'Döviz', 'Kripto']) {
          await tester.tap(find.text(type));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: type);
          await tester.tap(find.text('←'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('S4 deposit form with the custom term and an error', (tester) async {
        _phone(tester, scale);
        await _pumpS4(tester, Routes.depositForm);
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Ziraat Bankası Kadıköy');
        await tester.enterText(fields.at(1), '1.250.000,00');
        await tester.enterText(fields.at(2), '42,5');
        await tester.tap(find.text('Özel'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Mevduatı kaydet'));
        await tester.pumpAndSettle();
        expect(find.text('Vade gün sayısını girin.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      for (final (name, args) in [
        ('buy', const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1')),
        (
          'sell',
          const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell),
        ),
        ('edit', TransactionFormArgs.edit(sampleTransactions.first, instrumentId: 'ceyrek')),
        ('cash', const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6')),
        ('crypto', const TransactionFormArgs(instrumentId: 'BTC', holdingId: 'h4')),
      ]) {
        testWidgets('S5 $name', (tester) async {
          await pumpTransactionForm(tester, args, size: const Size(_width, 2400));
          await _relayout(tester, scale);
          await tester.pump();
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('settings', (tester) async {
        _phone(tester, scale);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsRepository(await SharedPreferences.getInstance());
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => PreferencesViewModel(settings),
            child: MaterialApp(theme: birikimTheme(Brightness.light), home: const SettingsScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('confirm sheet on a short phone, with the keyboard up', (tester) async {
        _phone(tester, scale, height: 700);
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(
          MaterialApp(
            theme: birikimTheme(Brightness.light),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showConfirmSheet(
                  context,
                  title: 'Hesap ve tüm veriler silinsin mi?',
                  body:
                      'Tüm varlıklarınız, işlemleriniz ve ayarlarınız kalıcı olarak silinir. '
                      'Bu işlem geri alınamaz.',
                  confirmLabel: 'Hesabı sil',
                  confirmWord: 'SİL',
                ),
                child: const Text('aç'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('aç'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The action can be reached by scrolling.
        await tester.scrollUntilVisible(
          find.text('Hesabı sil'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }
}
