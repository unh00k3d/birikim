// S6 › Veri and Hesap (US-6.3, 6.4, 6.5): refresh, TÜFE coverage, sources,
// change password, sign out and delete the account.
import 'package:birikim/app.dart';
import 'package:birikim/core/app_config.dart';
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/app_user.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/auth/auth_screen.dart';
import 'package:birikim/ui/settings/account_view_model.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/shared/session_view_model.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/fake_auth.dart';
import 'support/settings_harness.dart';

const _stale = 'Güvenlik için çıkış yapıp yeniden giriş yapın, sonra tekrar deneyin.';
const _offline = 'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin.';

InMemoryPortfolioRepository _sample() =>
    InMemoryPortfolioRepository(holdings: sampleHoldings, transactions: sampleTransactions);

/// S6 with its dependencies; [auth] decides who is signed in.
Future<void> _pumpS6(
  WidgetTester tester, {
  FakeAuthRepository? auth,
  InMemoryPortfolioRepository? portfolio,
  FakePriceRepository? prices,
  TufeSeries? tufe,
  FakeConnectivity? connectivity,
  Brightness brightness = Brightness.light,
}) async {
  // A tall phone, so the whole list is built.
  tester.view.physicalSize = const Size(1200, 3000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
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
        MaterialApp(theme: birikimTheme(brightness), home: const SettingsScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

BirikimSettingRow _row(WidgetTester tester, String title) =>
    tester.widget<BirikimSettingRow>(find.widgetWithText(BirikimSettingRow, title));

Future<void> _tapRow(WidgetTester tester, String title) async {
  final row = find.widgetWithText(BirikimSettingRow, title);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

SessionViewModel _session(WidgetTester tester) =>
    Provider.of<SessionViewModel>(tester.element(find.byType(SettingsScreen)), listen: false);

/// Lets the toast go, so no timer is left at the end of a test.
Future<void> _toastGone(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}

void main() {
  group('Veri', () {
    testWidgets('shows the price time, the TÜFE coverage and the sources', (tester) async {
      final at = DateTime.now().subtract(const Duration(minutes: 1));
      await _pumpS6(tester, prices: FakePriceRepository(pricesAt(at)));
      expect(find.text('VERİ'), findsOneWidget);
      final hh = at.hour.toString().padLeft(2, '0'), mm = at.minute.toString().padLeft(2, '0');
      expect(_row(tester, 'Fiyatları şimdi yenile').value, '$hh:$mm');
      // syntheticTufe runs Jan 2024 – Sep 2026, as in the design.
      expect(_row(tester, 'Enflasyon verisi').value, 'TÜFE: Eylül 2026');
      expect(find.text('33 aylık endeks · ilk ay Ocak 2024'), findsOneWidget);
      expect(find.textContaining('Altın ve döviz: Truncgil · Kripto: CoinGecko'), findsOneWidget);
      expect(find.textContaining('Enflasyon: TCMB / TÜİK'), findsOneWidget);
    });

    testWidgets('prices from an earlier day show the day too', (tester) async {
      final at = DateTime(2026, 10, 20, 18, 40);
      await _pumpS6(
        tester,
        prices: FakePriceRepository(pricesAt(at)),
        connectivity: FakeConnectivity(offline: true),
      );
      expect(_row(tester, 'Fiyatları şimdi yenile').value, '20.10 18:40');
    });

    testWidgets('no TÜFE data shows a dash and no coverage line', (tester) async {
      await _pumpS6(tester, tufe: TufeSeries.empty);
      expect(_row(tester, 'Enflasyon verisi').value, '—');
      expect(_row(tester, 'Enflasyon verisi').subtitle, isNull);
    });

    testWidgets('"Fiyatları şimdi yenile" refreshes and confirms', (tester) async {
      final prices = FakePriceRepository(samplePrices());
      await _pumpS6(tester, prices: prices);
      final before = prices.refreshCount;
      await _tapRow(tester, 'Fiyatları şimdi yenile');
      expect(prices.refreshCount, before + 1);
      expect(find.text('Fiyatlar güncellendi.'), findsOneWidget);
      await _toastGone(tester);
    });
  });

  group('Hesap', () {
    testWidgets('shows the account with its actions', (tester) async {
      await _pumpS6(tester, auth: FakeAuthRepository(restored: elif));
      expect(find.text('HESAP'), findsOneWidget);
      expect(_row(tester, 'Elif Yıldız').subtitle, 'elif@ornek.com');
      expect(_row(tester, 'Şifre değiştir').value, '›');
      expect(find.text('Çıkış yap'), findsOneWidget);
      final c = tester.element(find.byType(SettingsScreen)).colors;
      expect(_row(tester, 'Hesabı ve tüm verileri sil').titleColor, c.negative);
      // No admin section: TÜFE is updated by the monthly Action.
      expect(find.text('YÖNETİCİ'), findsNothing);
    });

    testWidgets('renders in the dark theme', (tester) async {
      await _pumpS6(
        tester,
        auth: FakeAuthRepository(restored: elif),
        brightness: Brightness.dark,
      );
      expect(find.text('HESAP'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an account without a password or name', (tester) async {
      const google = AppUser(uid: 'g', email: 'elif@gmail.com', hasPassword: false);
      await _pumpS6(tester, auth: FakeAuthRepository(restored: google));
      expect(find.text('elif@gmail.com'), findsOneWidget);
      expect(find.text('Şifre değiştir'), findsNothing);
    });

    testWidgets('"Şifre değiştir" mails a reset link', (tester) async {
      final auth = FakeAuthRepository(restored: elif);
      await _pumpS6(tester, auth: auth);
      await _tapRow(tester, 'Şifre değiştir');
      expect(auth.calls, ['reset elif@ornek.com']);
      expect(
        find.text('Şifre sıfırlama bağlantısı elif@ornek.com adresine gönderildi.'),
        findsOneWidget,
      );
      await _toastGone(tester);
    });

    testWidgets('a failed reset says why', (tester) async {
      final auth = FakeAuthRepository(restored: elif)
        ..failAccountWith = FirebaseAuthException(code: 'network-request-failed');
      await _pumpS6(tester, auth: auth);
      await _tapRow(tester, 'Şifre değiştir');
      expect(find.text(_offline), findsOneWidget);
      await _toastGone(tester);
    });

    testWidgets('"Çıkış yap" asks first', (tester) async {
      final auth = FakeAuthRepository(restored: elif);
      await _pumpS6(tester, auth: auth);
      await _tapRow(tester, 'Çıkış yap');
      expect(find.text('Çıkış yapılsın mı?'), findsOneWidget);
      expect(find.text('Verileriniz bulutta kalır.'), findsOneWidget);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(auth.calls, isEmpty);

      await _tapRow(tester, 'Çıkış yap');
      await tester.tap(find.text('Çıkış yap').last);
      await tester.pumpAndSettle();
      expect(auth.calls, ['signOut']);
      expect(_session(tester).user, isNull);
      expect(_session(tester).notice, (message: 'Çıkış yapıldı.', signUp: false));
    });

    testWidgets('deleting needs SİL, then deletes the data and the account', (tester) async {
      final auth = FakeAuthRepository(restored: elif);
      final repo = _sample();
      await _pumpS6(tester, auth: auth, portfolio: repo);
      await _tapRow(tester, 'Hesabı ve tüm verileri sil');
      expect(find.text('Hesap kalıcı olarak silinsin mi?'), findsOneWidget);
      await tester.tap(find.text('Hesabı sil'));
      await tester.pumpAndSettle();
      expect(auth.calls, isEmpty, reason: 'disabled until SİL is typed');

      await tester.enterText(find.byType(TextField), 'SİL');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await tester.pumpAndSettle();
      expect(auth.calls, ['ensureRecentSignIn', 'delete']);
      final portfolio = Provider.of<PortfolioViewModel>(
        tester.element(find.byType(SettingsScreen)),
        listen: false,
      );
      expect(portfolio.holdings, isEmpty);
      expect(portfolio.transactions, isEmpty);
      expect(_session(tester).notice, (message: AccountViewModel.deletedMessage, signUp: true));
    });
  });

  group('AccountViewModel', () {
    late FakeAuthRepository auth;
    late InMemoryPortfolioRepository repo;
    late SessionViewModel session;
    var offline = false;

    AccountViewModel vm() =>
        AccountViewModel(auth: auth, portfolio: repo, session: session, isOffline: () => offline);

    setUp(() async {
      auth = FakeAuthRepository(restored: elif);
      repo = _sample();
      session = SessionViewModel(auth);
      offline = false;
      await Future<void>.delayed(Duration.zero);
    });

    tearDown(() => session.dispose());

    test('a sign-in that is too old deletes nothing', () async {
      auth.staleSignIn = FirebaseAuthException(code: 'requires-recent-login');
      expect(await vm().deleteAccount(), _stale);
      expect(auth.calls, ['ensureRecentSignIn']);
      expect(await repo.watchHoldings('elif').first, sampleHoldings);
      expect(session.user, elif);
      expect(session.notice, isNull);
    });

    test('offline deletes nothing', () async {
      offline = true;
      expect(await vm().deleteAccount(), _offline);
      expect(auth.calls, isEmpty);
      expect(await repo.watchHoldings('elif').first, sampleHoldings);
    });

    test('a failed sign-out keeps the user and leaves no notice', () async {
      auth.failAccountWith = FirebaseAuthException(code: 'unknown');
      final account = vm();
      expect(await account.signOut(), 'Bir hata oluştu. Lütfen tekrar deneyin.');
      expect(session.user, elif);
      expect(session.notice, isNull);
      expect(account.busy, isFalse);
    });

    test('the notice is shown once', () async {
      await vm().signOut();
      expect(session.takeNotice(), (message: 'Çıkış yapıldı.', signUp: false));
      expect(session.takeNotice(), isNull);
    });
  });

  group('whole app', () {
    void fakeConnectivity() {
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

    Future<void> openSettings(WidgetTester tester, FakeAuthRepository auth) async {
      fakeConnectivity();
      tester.view.physicalSize = const Size(1200, 3000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsRepository(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        BirikimApp(
          settings: settings,
          backend: Backend.memory,
          prices: PriceMode.sample,
          auth: auth,
        ),
      );
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(Scaffold).first)).pushNamed(Routes.settings);
      await tester.pumpAndSettle();
    }

    testWidgets('after signing out S1 says so', (tester) async {
      await openSettings(tester, FakeAuthRepository(restored: elif));
      await _tapRow(tester, 'Çıkış yap');
      await tester.tap(find.text('Çıkış yap').last);
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text('Çıkış yapıldı.'), findsOneWidget);
    });

    testWidgets('after deleting the account S1 opens on sign-up', (tester) async {
      await openSettings(tester, FakeAuthRepository(restored: elif));
      await _tapRow(tester, 'Hesabı ve tüm verileri sil');
      await tester.enterText(find.byType(TextField), 'sil');
      await tester.pump();
      await tester.tap(find.text('Hesabı sil'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text(AccountViewModel.deletedMessage), findsOneWidget);
      expect(find.text('Şifre tekrar'), findsOneWidget);
    });

    testWidgets('the local user has no Hesap section', (tester) async {
      await openSettings(tester, FakeAuthRepository(restored: AppUser.local));
      expect(find.text('VERİ'), findsOneWidget);
      expect(find.text('HESAP'), findsNothing);
    });
  });
}
