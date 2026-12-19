import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/auth_repository.dart';
import 'package:birikim/data/repositories/portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
import 'package:birikim/ui/shared/birikim_segmented.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/haptics.dart';
import 'support/reading_order.dart';
import 'support/settings_harness.dart';

/// Pumps S6 inside an app whose theme follows [PreferencesViewModel], as in
/// `BirikimApp`, starting from the given stored preferences.
Future<void> pumpSettings(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  AuthRepository? auth,
  PortfolioRepository? portfolio,
  FakePriceRepository? prices,
  TufeSeries? tufe,
  FakeConnectivity? connectivity,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => PreferencesViewModel(settings),
      child: withSettingsDeps(
        auth: auth,
        portfolio: portfolio,
        prices: prices,
        tufe: tufe,
        connectivity: connectivity,
        Consumer<PreferencesViewModel>(
          builder: (_, prefs, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: birikimTheme(Brightness.light),
            darkTheme: birikimTheme(Brightness.dark),
            themeMode: prefs.themeMode,
            home: const SettingsScreen(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// A fresh read of what is stored on the device.
Future<SettingsRepository> stored() async =>
    SettingsRepository(await SharedPreferences.getInstance());

/// The value on the right of the row titled [title], or null.
String? rowValue(WidgetTester tester, String title) =>
    tester.widget<BirikimSettingRow>(find.widgetWithText(BirikimSettingRow, title)).value;

/// The mode selected in the "Tema" segmented control.
ThemeMode selectedTheme(WidgetTester tester) =>
    tester.widget<BirikimSegmented<ThemeMode>>(find.byType(BirikimSegmented<ThemeMode>)).selected;

Brightness brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(SettingsScreen))).brightness;

void main() {
  testWidgets('shows Görünüm, Veri and the about footer; no Hesap without an account', (
    tester,
  ) async {
    await pumpSettings(tester);
    expect(find.text('Ayarlar'), findsOneWidget);
    expect(find.text('GÖRÜNÜM'), findsOneWidget);
    for (final u in DisplayUnit.values) {
      expect(find.text(u.label), findsOneWidget);
    }
    expect(find.text('Varsayılan birim — tüm tutarlar bu birimde gösterilir'), findsOneWidget);
    expect(rowValue(tester, '₺ Lira'), '✓');
    expect(rowValue(tester, r'$ Dolar'), isNull);
    expect(find.text('Tema'), findsOneWidget);
    for (final label in ['Sistem', 'Açık', 'Koyu']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(selectedTheme(tester), ThemeMode.system);
    expect(find.textContaining('yatırım tavsiyesi değildir'), findsOneWidget);
    expect(find.text('HESAP'), findsNothing);
    expect(find.text('Çıkış yap'), findsNothing);
  });

  testWidgets('reads the stored unit and theme', (tester) async {
    await pumpSettings(tester, stored: {'unit': 'XAU', 'themeMode': 'dark'});
    expect(rowValue(tester, 'Gram altın'), '✓');
    expect(rowValue(tester, '₺ Lira'), isNull);
    expect(selectedTheme(tester), ThemeMode.dark);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('choosing a default unit ticks like the S2 switcher', (tester) async {
    final haptics = recordHaptics(tester);
    await pumpSettings(tester);
    await tester.tap(find.text('₺ Lira')); // already the unit: nothing happens
    await tester.pump();
    expect(haptics, isEmpty);
    await tester.tap(find.text('Gram altın'));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    await tester.pump(const Duration(seconds: 3)); // let the toast go
    await tester.pumpAndSettle();
  });

  testWidgets('choosing a default unit moves the ✓, persists it and confirms', (tester) async {
    await pumpSettings(tester);
    await tester.tap(find.text(r'$ Dolar'));
    await tester.pump();
    expect(rowValue(tester, r'$ Dolar'), '✓');
    expect(rowValue(tester, '₺ Lira'), isNull);
    expect(find.text(r'Varsayılan birim: $ Dolar'), findsOneWidget);
    expect((await stored()).unit, DisplayUnit.usd);

    await tester.pump(const Duration(seconds: 3)); // let the toast go
    expect(find.text(r'Varsayılan birim: $ Dolar'), findsNothing);

    // Rebuilt from storage, as on the next launch.
    await pumpSettings(tester, stored: {'unit': 'USD'});
    expect(rowValue(tester, r'$ Dolar'), '✓');
  });

  testWidgets('Tema switches Sistem, Açık and Koyu, applies and persists', (tester) async {
    await pumpSettings(tester);
    expect(brightness(tester), Brightness.light); // the test device is light

    await tester.tap(find.text('Koyu'));
    await tester.pumpAndSettle();
    expect(selectedTheme(tester), ThemeMode.dark);
    expect(brightness(tester), Brightness.dark);
    expect((await stored()).themeMode, ThemeMode.dark);

    await tester.tap(find.text('Açık'));
    await tester.pumpAndSettle();
    expect(selectedTheme(tester), ThemeMode.light);
    expect(brightness(tester), Brightness.light);
    expect((await stored()).themeMode, ThemeMode.light);

    await tester.tap(find.text('Sistem'));
    await tester.pumpAndSettle();
    expect(selectedTheme(tester), ThemeMode.system);
    expect((await stored()).themeMode, ThemeMode.system);
  });

  testWidgets('Sistem follows the device brightness', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpSettings(tester);
    expect(selectedTheme(tester), ThemeMode.system);
    expect(brightness(tester), Brightness.dark);
  });

  testWidgets('"Tema" is read with its control, after the unit rows', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpSettings(tester);
    expectReadBefore(tester, 'Gram altın', 'Tema');
    expectReadBefore(tester, 'Tema', 'Sistem');
    semantics.dispose();
  });
}
