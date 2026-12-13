// Stage 5 makes Firebase the default backend on Android, where it is
// configured; elsewhere sqflite stays the default. BACKEND=sqlite starts
// from an empty portfolio, and BACKEND=memory still gives the sample one.

import 'package:birikim/app.dart';
import 'package:birikim/core/app_config.dart';
import 'package:birikim/data/local/app_database.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/ui/dashboard/empty_dashboard.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/ffi_database.dart';

Future<SettingsRepository> _settings() async {
  SharedPreferences.setMockInitialValues({});
  return SettingsRepository(await SharedPreferences.getInstance());
}

/// Lets the database calls finish (they need real async) and the screen
/// settle on what they returned.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// connectivity_plus has no platform side in tests: report Wi-Fi.
void _fakeConnectivity() {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('dev.fluttercommunity.plus/connectivity'),
    (_) async => ['wifi'],
  );
  messenger.setMockStreamHandler(
    const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
}

void main() {
  setUp(_fakeConnectivity);

  test('Firebase is the default on Android, sqflite elsewhere, no sample in sqflite', () {
    // Widget tests run as Android.
    expect(AppConfig.backend, Backend.firebase);
    expect(AppConfig.defaultBackend(TargetPlatform.linux), Backend.sqlite);
    expect(AppConfig.seedSampleIntoSqlite, isFalse);
  });

  testWidgets('first launch on sqflite shows the empty portfolio', (tester) async {
    final dir = await tester.runAsync(() => tempDbDir(addTearDown));
    final db = await tester.runAsync(
      () => AppDatabase.open(path: dbPath(dir!), factory: ffiFactory()),
    );
    addTearDown(() => tester.runAsync(() => db!.db.close()));
    final settings = await _settings();

    await tester.pumpWidget(
      BirikimApp(settings: settings, db: db, backend: Backend.sqlite, prices: PriceMode.sample),
    );
    await _settle(tester);

    expect(find.byType(EmptyDashboard), findsOneWidget);
    expect(find.text('İlk varlığınızı ekleyin'), findsOneWidget);
  });

  testWidgets('BACKEND=memory still starts with the sample portfolio', (tester) async {
    final settings = await _settings();

    await tester.pumpWidget(
      BirikimApp(settings: settings, backend: Backend.memory, prices: PriceMode.sample),
    );
    await tester.pumpAndSettle();

    expect(find.byType(EmptyDashboard), findsNothing);
    expect(find.byType(AddHoldingFab), findsOneWidget);
  });
}
