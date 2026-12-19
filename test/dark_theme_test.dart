// Dark theme polish: Material widgets we don't restyle (date picker,
// selection handles) use the token colours, and the system bar icons follow
// the theme the app shows.
import 'package:birikim/app.dart';
import 'package:birikim/core/app_config.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/app_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth.dart';

void main() {
  for (final b in Brightness.values) {
    final c = b == Brightness.dark ? BirikimColors.dark : BirikimColors.light;

    test('${b.name}: Material roles map to the tokens, without a tint', () {
      final t = birikimTheme(b);
      expect(t.colorScheme.surface, c.surface);
      expect(t.colorScheme.onSurface, c.ink);
      expect(t.colorScheme.primary, c.ink);
      expect(t.colorScheme.onPrimary, c.onInk);
      expect(t.colorScheme.surfaceTint, Colors.transparent);
      expect(t.textSelectionTheme.selectionHandleColor, c.gold);
    });

    test('${b.name}: the date picker uses the card surface and ink selection', () {
      final d = birikimTheme(b).datePickerTheme;
      expect(d.backgroundColor, c.surface);
      expect(d.surfaceTintColor, Colors.transparent);
      expect(d.dayBackgroundColor!.resolve({WidgetState.selected}), c.ink);
      expect(d.dayForegroundColor!.resolve({WidgetState.selected}), c.onInk);
      expect(d.dayForegroundColor!.resolve({}), c.ink);
      expect(d.todayBorder!.color, c.gold);
    });
  }

  test('bar icons are light on the dark theme and dark on the light one', () {
    final dark = birikimSystemBars(Brightness.dark);
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarColor, BirikimColors.dark.bg);
    final light = birikimSystemBars(Brightness.light);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);
    expect(light.statusBarColor, Colors.transparent);
  });

  testWidgets('Koyu on a light phone gives light bar icons', (tester) async {
    // The test platform is light; the stored choice is Koyu.
    SharedPreferences.setMockInitialValues({'themeMode': 'dark'});
    final settings = SettingsRepository(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      BirikimApp(
        settings: settings,
        backend: Backend.memory,
        prices: PriceMode.sample,
        auth: FakeAuthRepository(restored: AppUser.local),
      ),
    );
    await tester.pump();
    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarIconBrightness, Brightness.light);
  });

  testWidgets('the date picker opens in the dark theme without errors', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 11, 20),
              firstDate: DateTime(2020),
              lastDate: DateTime(2026, 11, 27),
            ),
            child: const Text('aç'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
