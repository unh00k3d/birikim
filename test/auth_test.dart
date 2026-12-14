// S1 sign in / sign up and the AuthGate (US-1.1, 1.2, 1.6).
import 'dart:async';

import 'package:birikim/app.dart';
import 'package:birikim/core/app_config.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/auth_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/app_user.dart';
import 'package:birikim/ui/auth/auth_screen.dart';
import 'package:birikim/ui/auth/auth_view_model.dart';
import 'package:birikim/ui/dashboard/dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth.dart';

/// Pumps S1 alone with [auth].
Future<AuthViewModel> _pumpAuth(
  WidgetTester tester,
  FakeAuthRepository auth, {
  Brightness brightness = Brightness.light,
  bool google = false,
}) async {
  final vm = AuthViewModel(auth);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: vm,
      child: MaterialApp(
        theme: birikimTheme(brightness),
        home: AuthScreen(google: google),
      ),
    ),
  );
  return vm;
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is Semantics && w.properties.label == label && w.child is TextField,
);

Future<void> _type(WidgetTester tester, String label, String text) =>
    tester.enterText(find.descendant(of: _field(label), matching: find.byType(TextField)), text);

/// Taps the main button, scrolling to it first (it is below the fold in
/// sign-up on the 800×600 test screen).
Future<void> _tapCta(WidgetTester tester, String label) async {
  final cta = find.text(label).last;
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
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

/// The whole app on the in-memory backend with [auth] in place of Firebase.
Future<void> _pumpApp(WidgetTester tester, AuthRepository auth) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    BirikimApp(settings: settings, backend: Backend.memory, prices: PriceMode.sample, auth: auth),
  );
}

void main() {
  group('AuthViewModel', () {
    test('sign-in checks the email and password length', () {
      final vm = AuthViewModel(FakeAuthRepository());
      vm.email = 'elif';
      expect(vm.validate(), 'Geçerli bir e-posta adresi girin.');
      vm.email = ' elif@ornek.com ';
      vm.password = '12345';
      expect(vm.validate(), 'Şifre en az 6 karakter olmalı.');
      vm.password = '123456';
      expect(vm.validate(), isNull);
    });

    test('sign-up also needs a name and matching passwords', () {
      final vm = AuthViewModel(FakeAuthRepository())..setMode(AuthMode.signUp);
      vm
        ..email = 'elif@ornek.com'
        ..password = 'birikim'
        ..passwordRepeat = 'birikim';
      expect(vm.validate(), 'Adınızı girin.');
      vm.name = 'Elif Yıldız';
      vm.passwordRepeat = 'birikin';
      expect(vm.validate(), 'Şifreler eşleşmiyor.');
      vm.passwordRepeat = 'birikim';
      expect(vm.validate(), isNull);
    });

    test('an invalid form is not sent', () async {
      final auth = FakeAuthRepository();
      final vm = AuthViewModel(auth)..email = 'elif';
      await vm.submit();
      expect(auth.calls, isEmpty);
      expect(vm.error, 'Geçerli bir e-posta adresi girin.');
    });

    test('submit signs in or up with the trimmed values', () async {
      final auth = FakeAuthRepository();
      final vm = AuthViewModel(auth)
        ..email = ' elif@ornek.com '
        ..password = 'birikim';
      await vm.submit();
      vm
        ..setMode(AuthMode.signUp)
        ..name = ' Elif Yıldız '
        ..passwordRepeat = 'birikim';
      await vm.submit();
      expect(auth.calls, ['signIn elif@ornek.com', 'signUp Elif Yıldız elif@ornek.com']);
      expect(vm.error, isNull);
      expect(vm.busy, isFalse);
    });

    test('switching mode clears the error', () async {
      final vm = AuthViewModel(FakeAuthRepository());
      await vm.submit();
      expect(vm.error, isNotNull);
      vm.setMode(AuthMode.signUp);
      expect(vm.error, isNull);
    });

    test('being disposed while signing in is not an error', () async {
      final auth = FakeAuthRepository()..afterSignIn = Completer<void>();
      final vm = AuthViewModel(auth)
        ..email = 'elif@ornek.com'
        ..password = 'birikim';
      final done = vm.submit();
      vm.dispose(); // the gate swaps S1 for the dashboard
      auth.afterSignIn!.complete();
      await done;
    });
  });

  group('S1 screen', () {
    testWidgets('opens on sign-in with e-mail and password', (tester) async {
      await _pumpAuth(tester, FakeAuthRepository());
      expect(find.text('Birikim'), findsOneWidget);
      expect(find.textContaining('birikiminiz enflasyonu yendi mi?'), findsOneWidget);
      expect(_field('E-posta'), findsOneWidget);
      expect(_field('Şifre'), findsOneWidget);
      expect(_field('Ad soyad'), findsNothing);
      expect(_field('Şifre tekrar'), findsNothing);
      // "Giriş yap" is both the selected segment and the button.
      expect(find.text('Giriş yap'), findsNWidgets(2));
    });

    testWidgets('sign-up adds name and repeat and keeps typed values', (tester) async {
      await _pumpAuth(tester, FakeAuthRepository());
      await _type(tester, 'E-posta', 'elif@ornek.com');
      await tester.tap(find.text('Hesap oluştur'));
      await tester.pumpAndSettle();

      expect(_field('Ad soyad'), findsOneWidget);
      expect(_field('Şifre tekrar'), findsOneWidget);
      expect(find.text('Hesap oluştur'), findsNWidgets(2));
      // The name field is new and empty; the email stays in its own field.
      final name = find.descendant(of: _field('Ad soyad'), matching: find.byType(TextField));
      expect(tester.widget<TextField>(name).controller!.text, isEmpty);
      expect(find.text('elif@ornek.com'), findsOneWidget);

      await _type(tester, 'Ad soyad', 'Elif Yıldız');
      await tester.tap(find.text('Giriş yap'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hesap oluştur').first);
      await tester.pumpAndSettle();
      expect(find.text('Elif Yıldız'), findsOneWidget);
    });

    testWidgets('a validation error shows in the error box', (tester) async {
      final auth = FakeAuthRepository();
      await _pumpAuth(tester, auth);
      await _type(tester, 'E-posta', 'elif@ornek.com');
      await _type(tester, 'Şifre', '123');
      await _tapCta(tester, 'Giriş yap');
      await tester.pump();

      expect(find.byType(AuthMessageBox), findsOneWidget);
      expect(find.text('Şifre en az 6 karakter olmalı.'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('a valid sign-up calls the repository', (tester) async {
      final auth = FakeAuthRepository();
      await _pumpAuth(tester, auth);
      await tester.tap(find.text('Hesap oluştur'));
      await tester.pumpAndSettle();
      await _type(tester, 'Ad soyad', 'Elif Yıldız');
      await _type(tester, 'E-posta', 'elif@ornek.com');
      await _type(tester, 'Şifre', 'birikim');
      await _type(tester, 'Şifre tekrar', 'birikim');
      await _tapCta(tester, 'Hesap oluştur');
      await tester.pump();

      expect(auth.calls, ['signUp Elif Yıldız elif@ornek.com']);
      expect(find.byType(AuthMessageBox), findsNothing);
    });

    testWidgets('"Şifremi unuttum" mails a reset link (US-1.4)', (tester) async {
      final auth = FakeAuthRepository();
      await _pumpAuth(tester, auth);
      await _type(tester, 'E-posta', 'elif@ornek.com');
      await _tapCta(tester, 'Şifremi unuttum');
      await tester.pumpAndSettle();

      expect(_field('Şifre'), findsNothing);
      expect(find.text('Girişe dön'), findsOneWidget);
      // The email typed for sign-in stays.
      expect(find.text('elif@ornek.com'), findsOneWidget);
      await _tapCta(tester, 'Sıfırlama e-postası gönder');
      await tester.pumpAndSettle();
      expect(auth.calls, ['reset elif@ornek.com']);
      expect(find.byType(AuthInfoBox), findsOneWidget);
      expect(
        find.text('elif@ornek.com adresine şifre sıfırlama bağlantısı gönderildi.'),
        findsOneWidget,
      );

      await _tapCta(tester, 'Girişe dön');
      await tester.pumpAndSettle();
      expect(_field('Şifre'), findsOneWidget);
      expect(find.byType(AuthInfoBox), findsNothing);
      expect(find.text('Şifremi unuttum'), findsOneWidget);
    });

    testWidgets('a reset needs a valid email', (tester) async {
      final auth = FakeAuthRepository();
      await _pumpAuth(tester, auth);
      await _tapCta(tester, 'Şifremi unuttum');
      await tester.pumpAndSettle();
      await _type(tester, 'E-posta', 'elif');
      await _tapCta(tester, 'Sıfırlama e-postası gönder');
      await tester.pump();
      expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('Google sign-in only shows when it is turned on (US-1.3)', (tester) async {
      await _pumpAuth(tester, FakeAuthRepository());
      expect(find.text('Google ile devam et'), findsNothing);

      final auth = FakeAuthRepository();
      await _pumpAuth(tester, auth, google: true);
      await tester.pumpAndSettle();
      final google = find.text('Google ile devam et');
      await tester.ensureVisible(google);
      await tester.pumpAndSettle();
      await tester.tap(google);
      await tester.pump();
      expect(auth.calls, ['google']);

      // Not on the reset form.
      await _tapCta(tester, 'Şifremi unuttum');
      await tester.pumpAndSettle();
      expect(find.text('Google ile devam et'), findsNothing);
    });

    testWidgets('renders in the dark theme', (tester) async {
      await _pumpAuth(tester, FakeAuthRepository(), brightness: Brightness.dark);
      expect(tester.takeException(), isNull);
      expect(find.byType(AuthScreen), findsOneWidget);
    });
  });

  group('AuthGate', () {
    setUp(_fakeConnectivity);

    testWidgets('without Firebase the app opens on the dashboard', (tester) async {
      await _pumpApp(tester, LocalAuthRepository());
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(AuthScreen), findsNothing);
    });

    testWidgets('signed out shows S1; signing in replaces it with the dashboard', (tester) async {
      final auth = FakeAuthRepository();
      await _pumpApp(tester, auth);
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);

      await _type(tester, 'E-posta', 'elif@ornek.com');
      await _type(tester, 'Şifre', 'birikim');
      await _tapCta(tester, 'Giriş yap');
      await tester.pumpAndSettle();

      expect(auth.calls, ['signIn elif@ornek.com']);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(AuthScreen), findsNothing);
      // No way back to S1.
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      expect(nav.canPop(), isFalse);
    });

    testWidgets('sign-up that finishes after the switch does not throw', (tester) async {
      final auth = FakeAuthRepository()..afterSignIn = Completer<void>();
      await _pumpApp(tester, auth);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hesap oluştur'));
      await tester.pumpAndSettle();
      await _type(tester, 'Ad soyad', 'Elif Yıldız');
      await _type(tester, 'E-posta', 'elif@ornek.com');
      await _type(tester, 'Şifre', 'birikim');
      await _type(tester, 'Şifre tekrar', 'birikim');
      await _tapCta(tester, 'Hesap oluştur');
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      auth.afterSignIn!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a restored session opens on the dashboard', (tester) async {
      final user = const AppUser(uid: 'elif', email: 'elif@ornek.com');
      await _pumpApp(tester, FakeAuthRepository(restored: user));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(AuthScreen), findsNothing);
    });
  });
}
