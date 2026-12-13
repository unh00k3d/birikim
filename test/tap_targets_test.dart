// Every control takes taps over at least 48 × 48 dp (Android's minimum)
// while it is drawn at its design size: a tap just outside the drawn edge
// still lands.
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_button.dart';
import 'package:birikim/ui/shared/birikim_segmented.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';
import 'support/transaction_form_harness.dart';
import 'support/settings_harness.dart';

/// The drawn box of the decorated container around [text].
Rect _box(WidgetTester tester, Finder text) => tester.getRect(
  find
      .ancestor(
        of: text,
        matching: find.byWidgetPredicate((w) => w is Container && w.decoration != null),
      )
      .first,
);

Future<void> _waitForToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('↻ and Ayarlar are drawn 40 dp high but take taps 4 dp around', (tester) async {
    final prices = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, priceRepository: prices);
    final refresh = _box(tester, find.text('↻'));
    expect(refresh.size, const Size.square(BirikimSize.iconButton));

    var before = prices.refreshCount;
    await tester.tapAt(refresh.topCenter - const Offset(0, 3.5));
    await tester.pump();
    expect(prices.refreshCount, before + 1);
    await _waitForToast(tester);

    before = prices.refreshCount;
    await tester.tapAt(refresh.centerLeft - const Offset(3.5, 0));
    await tester.pump();
    expect(prices.refreshCount, before + 1);
    await _waitForToast(tester);

    final settings = _box(tester, find.text('Ayarlar'));
    expect(settings.height, BirikimSize.iconButton);
    await tester.tapAt(settings.bottomCenter + const Offset(0, 3.5));
    await tester.pumpAndSettle();
    expect(find.text('route:${Routes.settings}:null'), findsOneWidget);
  });

  testWidgets('the unit switcher takes taps 3 dp above and below its track', (tester) async {
    await pumpDashboard(tester);
    final track = tester.getRect(find.byType(BirikimSegmented<DisplayUnit>));
    expect(track.height, BirikimSize.segment + 6);
    await tester.tapAt(Offset(tester.getCenter(find.text(r'$ Dolar')).dx, track.top - 2.5));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<BirikimSegmented<DisplayUnit>>(find.byType(BirikimSegmented<DisplayUnit>))
          .selected,
      DisplayUnit.usd,
    );
    await tester.tapAt(Offset(tester.getCenter(find.text('Gram altın')).dx, track.bottom + 2.5));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<BirikimSegmented<DisplayUnit>>(find.byType(BirikimSegmented<DisplayUnit>))
          .selected,
      DisplayUnit.gramGold,
    );
  });

  testWidgets('the 44 dp back button takes taps 48 dp wide and high', (tester) async {
    await pumpHoldingDetail(tester, 'h1');
    final back = tester.getRect(
      find.ancestor(of: find.text('←'), matching: find.byType(SizedBox)).first,
    );
    expect(back.size, const Size.square(BirikimSize.backButton));
    await tester.tapAt(back.centerRight + const Offset(3.5, 0));
    await tester.pumpAndSettle();
    expect(find.text('Ana sayfa'), findsOneWidget);
  });

  testWidgets('Vazgeç and Alış | Satış take taps over 48 dp', (tester) async {
    await pumpTransactionForm(
      tester,
      const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
    );
    // The segment takes taps over the track padding too.
    final track = tester.getRect(find.byType(BirikimSegmented<TxSide>));
    expect(track.height, kMinInteractiveDimension);
    await tester.tapAt(Offset(tester.getCenter(find.text('Satış')).dx, track.top + 1.5));
    await tester.pumpAndSettle();
    expect(
      tester.widget<BirikimSegmented<TxSide>>(find.byType(BirikimSegmented<TxSide>)).selected,
      TxSide.sell,
    );

    await tester.tapAt(tester.getCenter(find.text('Vazgeç')) - const Offset(0, 23.5));
    await tester.pumpAndSettle();
    expect(find.text('Ana sayfa'), findsOneWidget);
  });

  testWidgets('"İşlemi sil" takes taps 2 dp above and below its 44 dp', (tester) async {
    for (final dy in [-1.5, BirikimSize.minTouch + 1.5]) {
      await pumpTransactionForm(
        tester,
        TransactionFormArgs.edit(sampleTransactions.first, instrumentId: 'ceyrek'),
        size: const Size(400, 1400),
      );
      final button = tester.getRect(find.widgetWithText(BirikimButton, 'İşlemi sil'));
      expect(button.height, BirikimSize.minTouch);
      await tester.tapAt(Offset(button.center.dx, button.top + dy));
      await tester.pumpAndSettle();
      expect(find.text('İşlem silinsin mi?'), findsOneWidget, reason: 'dy $dy');
      await tester.tap(find.text('Vazgeç').last);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('deposit term chips take taps 2 dp below their 44 dp', (tester) async {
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
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: ChangeNotifierProvider.value(value: vm, child: const DepositFormScreen()),
      ),
    );
    final chip = _box(tester, find.text('181'));
    expect(chip.height, BirikimSize.minTouch);
    await tester.tapAt(chip.bottomCenter + const Offset(0, 1.5));
    await tester.pump();
    expect(vm.preset, 181);
    await tester.tapAt(_box(tester, find.text('365')).topCenter - const Offset(0, 1.5));
    await tester.pump();
    expect(vm.preset, 365);
  });

  testWidgets('the 34 dp theme control takes taps 7 dp above and below', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsRepository(await SharedPreferences.getInstance());
    final prefs = PreferencesViewModel(settings);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: prefs,
        child: withSettingsDeps(
          MaterialApp(theme: birikimTheme(Brightness.light), home: const SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final track = tester.getRect(find.byType(BirikimSegmented<ThemeMode>));
    expect(track.height, 34);
    await tester.tapAt(Offset(tester.getCenter(find.text('Koyu')).dx, track.top - 6.5));
    await tester.pump();
    expect(prefs.themeMode, ThemeMode.dark);
    await tester.tapAt(Offset(tester.getCenter(find.text('Açık')).dx, track.bottom + 6.5));
    await tester.pump();
    expect(prefs.themeMode, ThemeMode.light);
  });
}
