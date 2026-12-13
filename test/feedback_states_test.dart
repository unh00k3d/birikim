import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_toast.dart';
import 'package:birikim/ui/shared/count_up_text.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/transaction_form_harness.dart';
import 'support/settings_harness.dart';

Widget _app(Widget home) => MaterialApp(
  theme: birikimTheme(Brightness.light),
  home: home,
  onGenerateRoute: (s) =>
      MaterialPageRoute(settings: s, builder: (_) => Text('route:${s.name}:${s.arguments}')),
);

void main() {
  testWidgets('the deposit form announces every failed save, the same message too', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final vm = DepositFormViewModel(
      uid: 'local',
      repository: InMemoryPortfolioRepository(),
      today: DateTime.utc(2026, 10, 21),
    );
    await tester.pumpWidget(
      _app(ChangeNotifierProvider.value(value: vm, child: const DepositFormScreen())),
    );
    tester.takeAnnouncements();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Mevduatı kaydet'));
      await tester.pumpAndSettle();
    }
    final said = tester.takeAnnouncements().map((a) => a.message).toList();
    expect(said, ['Banka adını girin.', 'Banka adını girin.']);
  });

  testWidgets('"Sonuç yok" is announced as the search list empties', (tester) async {
    final semantics = tester.ensureSemantics();
    tester.view
      ..physicalSize = const Size(800, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final portfolio = PortfolioViewModel(
      uid: 'local',
      portfolio: InMemoryPortfolioRepository(),
      prices: FakePriceRepository(samplePrices()),
      inflation: FakeInflationRepository(syntheticTufe()),
      connectivity: FakeConnectivity(),
    );
    addTearDown(portfolio.dispose);
    await tester.pumpWidget(
      _app(
        ChangeNotifierProvider(
          create: (_) => AddHoldingViewModel(portfolio: portfolio),
          child: const AddHoldingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Kripto').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Sonuç yok'), findsOneWidget);
    expect(tester.getSemantics(find.text('Sonuç yok')), isSemantics(isLiveRegion: true));
    semantics.dispose();
  });

  testWidgets('S5 announces every failed save, the same message too', (tester) async {
    await pumpTransactionForm(
      tester,
      const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
    );
    tester.takeAnnouncements();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
    }
    final said = tester.takeAnnouncements().map((a) => a.message).toList();
    expect(said, hasLength(2));
    expect(said.toSet(), hasLength(1));
  });

  testWidgets('S5 fields lead to the next one from the keyboard', (tester) async {
    await pumpTransactionForm(
      tester,
      const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
    );
    final actions = tester
        .widgetList<TextField>(find.byType(TextField))
        .map((f) => f.textInputAction)
        .toList();
    expect(actions, [
      TextInputAction.next,
      TextInputAction.next,
      TextInputAction.next,
      TextInputAction.done,
    ]);
  });

  testWidgets('the status chip is a live region only when something is wrong', (tester) async {
    final semantics = tester.ensureSemantics();
    final at = DateTime(2026, 10, 21, 14, 2);
    for (final (chip, live) in [
      (StatusChip.live(pricesAt: at), false),
      (const StatusChip.refreshing(), false),
      (StatusChip.offline(pricesAt: at), true),
      (StatusChip.stale(pricesAt: at), true),
      (StatusChip.failed(pricesAt: at), true),
    ]) {
      await tester.pumpWidget(_app(Scaffold(body: chip)));
      expect(
        tester.getSemantics(find.bySemanticsLabel(chip.label)),
        isSemantics(isLiveRegion: live),
        reason: chip.status.name,
      );
    }
    semantics.dispose();
  });

  testWidgets('the toast stays 6 s while a screen reader is on', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showBirikimToast(context, 'İşlem kaydedildi.'),
            child: const Text('göster'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('göster'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('İşlem kaydedildi.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('İşlem kaydedildi.'), findsNothing);
  });

  testWidgets('choosing the unit already selected shows no toast', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsRepository(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => PreferencesViewModel(settings),
        child: withSettingsDeps(_app(const SettingsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('₺ Lira'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Varsayılan birim:'), findsNothing);
    await tester.tap(find.text(r'$ Dolar'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(r'Varsayılan birim: $ Dolar'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('counting up jumps to the new value when animations are off', (tester) async {
    Widget count(double v) => MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: _app(CountUpText(value: v, format: (x) => x.toStringAsFixed(0))),
    );
    await tester.pumpWidget(count(100));
    await tester.pumpWidget(count(200));
    expect(find.text('200'), findsOneWidget);
  });
}
