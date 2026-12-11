// S1 error messages and staying signed in (US-1.5, 1.6).
import 'dart:async';

import 'package:birikim/app.dart';
import 'package:birikim/core/app_config.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/firebase_auth_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/app_user.dart';
import 'package:birikim/ui/auth/auth_screen.dart';
import 'package:birikim/ui/auth/auth_view_model.dart';
import 'package:birikim/ui/dashboard/dashboard_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth.dart';

FirebaseAuthException _fail(String code) => FirebaseAuthException(code: code);

Finder _input(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label && w.child is TextField,
  ),
  matching: find.byType(TextField),
);

Future<void> _tapCta(WidgetTester tester) async {
  final cta = find.text('Giriş yap').last;
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
}

Future<void> _signIn(WidgetTester tester, {String password = 'birikim'}) async {
  await tester.enterText(_input('E-posta'), 'elif@ornek.com');
  await tester.enterText(_input('Şifre'), password);
  await _tapCta(tester);
  await tester.pumpAndSettle();
}

Future<void> _pumpAuth(WidgetTester tester, FakeAuthRepository auth) => tester.pumpWidget(
  ChangeNotifierProvider(
    create: (_) => AuthViewModel(auth),
    child: MaterialApp(theme: birikimTheme(Brightness.light), home: const AuthScreen()),
  ),
);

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

Future<void> _pumpApp(WidgetTester tester, FakeAuthRepository auth) async {
  SharedPreferences.setMockInitialValues({});
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  await tester.pumpWidget(
    BirikimApp(settings: settings, backend: Backend.memory, prices: PriceMode.sample, auth: auth),
  );
}

void main() {
  group('authErrorMessage', () {
    test('maps each Firebase code to the Turkish copy', () {
      const expected = {
        'invalid-email': 'Geçerli bir e-posta adresi girin.',
        'weak-password': 'Şifre en az 6 karakter olmalı.',
        'user-not-found': 'Bu e-posta ile kayıtlı bir hesap yok.',
        'wrong-password': 'Şifre hatalı. Tekrar deneyin veya şifrenizi sıfırlayın.',
        'invalid-credential': 'E-posta veya şifre hatalı. Tekrar deneyin.',
        'INVALID_LOGIN_CREDENTIALS': 'E-posta veya şifre hatalı. Tekrar deneyin.',
        'email-already-in-use': 'Bu e-posta ile zaten bir hesap var. Giriş yapmayı deneyin.',
        'network-request-failed':
            'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin.',
        'too-many-requests': 'Çok fazla deneme yapıldı. Lütfen biraz sonra tekrar deneyin.',
      };
      for (final MapEntry(:key, :value) in expected.entries) {
        expect(authErrorMessage(_fail(key)), value, reason: key);
      }
    });

    test('anything else gets the general message', () {
      const general = 'Bir hata oluştu. Lütfen tekrar deneyin.';
      expect(authErrorMessage(_fail('user-disabled')), general);
      expect(authErrorMessage(StateError('boom')), general);
    });
  });

  group('AuthViewModel errors', () {
    AuthViewModel signInVm(FakeAuthRepository auth) => AuthViewModel(auth)
      ..email = 'elif@ornek.com'
      ..password = 'birikim';

    test('a failed sign-in shows the mapped message', () async {
      final auth = FakeAuthRepository()..failWith = _fail('network-request-failed');
      final vm = signInVm(auth);
      await vm.submit();
      expect(vm.error, 'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin.');
      expect(vm.busy, isFalse);
      expect(vm.errorCount, 1);
    });

    test('every failed submit counts, also with the same message', () async {
      final auth = FakeAuthRepository();
      final vm = AuthViewModel(auth);
      await vm.submit();
      await vm.submit();
      expect(vm.error, 'Geçerli bir e-posta adresi girin.');
      expect(vm.errorCount, 2);
    });

    test('editing a field clears the error', () async {
      final auth = FakeAuthRepository()..failWith = _fail('invalid-credential');
      final vm = signInVm(auth);
      await vm.submit();
      expect(vm.error, isNotNull);
      var notified = 0;
      vm.addListener(() => notified++);
      vm.password = 'birikim2';
      expect(vm.error, isNull);
      expect(vm.password, 'birikim2');
      expect(notified, 1);
      vm.password = 'birikim3'; // no error left, nothing to redraw
      expect(notified, 1);
    });
  });

  group('S1 error box', () {
    testWidgets('a rejected sign-in shows the message and shakes with a haptic', (tester) async {
      final haptics = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
        return null;
      });
      final auth = FakeAuthRepository()..failWith = _fail('invalid-credential');
      await _pumpAuth(tester, auth);

      await _signIn(tester, password: 'yanlis1');
      expect(find.text('E-posta veya şifre hatalı. Tekrar deneyin.'), findsOneWidget);
      expect(haptics, contains('HapticFeedbackType.heavyImpact'));

      // Same message again: the box reacts again.
      haptics.clear();
      auth.failWith = _fail('invalid-credential');
      await _tapCta(tester);
      await tester.pump();
      await tester.pump();
      expect(haptics, contains('HapticFeedbackType.heavyImpact'));
      await tester.pumpAndSettle();
    });

    testWidgets('the message stays up while a retry is under way', (tester) async {
      final auth = FakeAuthRepository()..failWith = _fail('invalid-credential');
      await _pumpAuth(tester, auth);
      await _signIn(tester);
      expect(find.byType(AuthMessageBox), findsOneWidget);

      auth
        ..beforeAnswer = Completer<void>()
        ..failWith = _fail('invalid-credential');
      await _tapCta(tester);
      await tester.pump();
      expect(find.byType(AuthMessageBox), findsOneWidget);

      auth.beforeAnswer!.complete();
      await tester.pumpAndSettle();
      expect(find.text('E-posta veya şifre hatalı. Tekrar deneyin.'), findsOneWidget);
    });

    testWidgets('typing again removes the message', (tester) async {
      final auth = FakeAuthRepository()..failWith = _fail('too-many-requests');
      await _pumpAuth(tester, auth);
      await _signIn(tester);
      expect(find.byType(AuthMessageBox), findsOneWidget);

      await tester.enterText(_input('Şifre'), 'birikim1');
      await tester.pump();
      expect(find.byType(AuthMessageBox), findsNothing);
    });

    /// Horizontal offset of the error box 60 ms into a failed sign-in.
    Future<double> shiftAfterFailure(WidgetTester tester) async {
      final auth = FakeAuthRepository()..failWith = _fail('invalid-credential');
      await _pumpAuth(tester, auth);
      await tester.enterText(_input('E-posta'), 'elif@ornek.com');
      await tester.enterText(_input('Şifre'), 'birikim');
      await _tapCta(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final box = find.descendant(
        of: find.byType(AuthMessageBox),
        matching: find.byType(Container),
      );
      final x = tester.getTopLeft(box).dx - tester.getTopLeft(find.text('E-posta')).dx;
      await tester.pumpAndSettle();
      return x;
    }

    testWidgets('the box shakes when animations are on', (tester) async {
      expect(await shiftAfterFailure(tester), isNot(0));
    });

    testWidgets('no shake with animations turned off', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      expect(await shiftAfterFailure(tester), 0);
    });
  });

  group('staying signed in', () {
    setUp(_fakeConnectivity);

    testWidgets('while the session is restored neither S1 nor the dashboard shows', (tester) async {
      final auth = FakeAuthRepository(restoreLater: true);
      await _pumpApp(tester, auth);
      await tester.pump();
      expect(find.byType(AuthScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsNothing);

      auth.restore(const AppUser(uid: 'elif', email: 'elif@ornek.com'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(AuthScreen), findsNothing);
    });

    testWidgets('no saved session shows S1 once known', (tester) async {
      final auth = FakeAuthRepository(restoreLater: true);
      await _pumpApp(tester, auth);
      await tester.pump();
      expect(find.byType(AuthScreen), findsNothing);

      auth.restore(null);
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
    });

    testWidgets('a session that ends returns to S1', (tester) async {
      final auth = FakeAuthRepository(restored: const AppUser(uid: 'elif'));
      await _pumpApp(tester, auth);
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.byType(DashboardScreen), findsNothing);
    });
  });
}
