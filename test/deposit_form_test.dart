import 'dart:math' as math;

import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/haptics.dart';

final _today = DateTime.utc(2026, 10, 21);

DepositHolding _deposit({int termDays = 92}) => DepositHolding(
  id: 'd1',
  bank: 'Akbank',
  principal: 150000,
  ratePct: 42,
  startDate: parseDay('2026-08-15'),
  termDays: termDays,
  note: 'Faiz aylık',
);

/// Remembers the deposits written through the form.
class _Repo extends InMemoryPortfolioRepository {
  _Repo(DepositHolding? existing) : super(holdings: [?existing]);

  final saved = <DepositHolding>[];

  @override
  Future<String> addDeposit(String uid, DepositHolding d) async {
    saved.add(d);
    return super.addDeposit(uid, d);
  }

  @override
  Future<void> updateDeposit(String uid, DepositHolding d) async {
    saved.add(d);
    return super.updateDeposit(uid, d);
  }
}

/// Pumps the deposit form over a home page, the way S4 or S3 opens it.
/// Other routes render `route:<name>:<args>`.
Future<_Repo> _pump(
  WidgetTester tester, {
  DepositHolding? editing,
  Brightness brightness = Brightness.light,
}) async {
  // Tall enough to build the whole form (the test font is wider than ours).
  tester.view
    ..physicalSize = const Size(800, 1200)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo(editing);
  await tester.pumpWidget(
    MaterialApp(
      theme: birikimTheme(brightness),
      home: const Scaffold(body: Text('Ana sayfa')),
      onGenerateRoute: (s) => MaterialPageRoute(
        settings: s,
        builder: (_) => s.name == Routes.depositForm
            ? ChangeNotifierProvider(
                create: (_) => DepositFormViewModel(
                  uid: 'local',
                  repository: repo,
                  editing: editing,
                  today: _today,
                ),
                child: const DepositFormScreen(),
              )
            : Scaffold(body: Text('route:${s.name}:${s.arguments}')),
      ),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(Routes.depositForm);
  await tester.pumpAndSettle();
  return repo;
}

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);

Future<void> _fill(WidgetTester tester) async {
  await tester.enterText(_field('Banka'), 'Akbank');
  await tester.enterText(_field('Anapara (₺)'), '150.000');
  await tester.enterText(_field('Yıllık brüt faiz (%)'), '42');
  await tester.pump();
}

/// Lets the route change finish, checks the toast, then waits it out.
Future<void> _settleToast(WidgetTester tester, String message) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text(message), findsOneWidget);
  await tester.pump(BirikimMotion.toastDwell);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.text('Mevduatı kaydet'));
  await tester.pump();
}

void main() {
  group('DepositFormViewModel', () {
    DepositFormViewModel vm({DepositHolding? editing}) => DepositFormViewModel(
      uid: 'local',
      repository: InMemoryPortfolioRepository(),
      editing: editing,
      today: _today,
    );

    test('opens on today and 92 days, as in the design', () {
      final m = vm();
      expect(m.startDate, _today);
      expect(m.termDays, 92);
      expect(m.quote, isNull);
    });

    test('validates in the order of the form', () {
      final m = vm();
      expect(m.validate()?.message, 'Banka adını girin.');
      m.setBank('  ');
      expect(m.validate()?.message, 'Banka adını girin.');
      m.setBank('Akbank');
      expect(m.validate()?.message, 'Anapara sıfırdan büyük olmalı.');
      m.setPrincipal('0');
      expect(m.validate()?.message, 'Anapara sıfırdan büyük olmalı.');
      m.setPrincipal('150.000');
      expect(m.validate()?.message, 'Faiz oranını girin.');
      m.setRate('42');
      m.setStartDate(_today.add(const Duration(days: 1)));
      expect(m.validate()?.message, 'Başlangıç tarihi bugünden sonra olamaz.');
      m.setStartDate(_today);
      m.choosePreset(null);
      expect(m.validate()?.message, 'Vade gün sayısını girin.');
      m.setCustom('0');
      expect(m.validate()?.message, 'Vade gün sayısını girin.');
      m.setCustom('45');
      expect(m.validate(), isNull);
      expect(m.termDays, 45);
    });

    test('reads Turkish numbers', () {
      final m = vm()
        ..setPrincipal('150.000,50')
        ..setRate('42,5');
      expect(m.principal, 150000.5);
      expect(m.rate, 42.5);
    });

    test('edit with a custom term selects Özel', () {
      final m = vm(editing: _deposit(termDays: 120));
      expect(m.isCustom, isTrue);
      expect(m.customText, '120');
      expect(m.principalText, '150.000,00');
      expect(m.rateText, '42');
      expect(m.title, 'Mevduatı düzenle');
    });
  });

  for (final b in Brightness.values) {
    testWidgets('empty form shows the design defaults (${b.name})', (tester) async {
      await _pump(tester, brightness: b);
      expect(find.text('Vadeli mevduat'), findsOneWidget);
      expect(find.text('21.10.2026'), findsOneWidget);
      for (final t in ['32', '92', '181', '365', 'Özel']) {
        expect(find.text(t), findsOneWidget);
      }
      // The 92-day default term already gives the maturity day; the
      // amounts wait for the principal and rate.
      expect(find.text('21.01.2027'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('Gün sayısı'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('summary updates live with the terms', (tester) async {
    await _pump(tester);
    await _fill(tester);
    expect(find.text('21.01.2027'), findsOneWidget);
    expect(find.text('165.879,45 ₺'), findsOneWidget);
    expect(find.text('+15.879,45 ₺'), findsOneWidget);

    await tester.tap(find.text('365'));
    await tester.pump();
    expect(find.text('21.10.2027'), findsOneWidget);
    expect(find.text('213.000,00 ₺'), findsOneWidget);
  });

  testWidgets('Özel reveals the days field', (tester) async {
    await _pump(tester);
    await _fill(tester);
    await tester.tap(find.text('Özel'));
    await tester.pump();
    expect(find.text('Gün sayısı'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(3));

    await tester.enterText(find.byType(TextField).at(3), '45');
    await tester.pump();
    expect(find.text('05.12.2026'), findsOneWidget);
  });

  testWidgets('saving with errors shows the first one', (tester) async {
    final repo = await _pump(tester);
    await _save(tester);
    expect(find.text('Banka adını girin.'), findsOneWidget);

    await tester.enterText(_field('Banka'), 'Akbank');
    await tester.pump();
    expect(find.text('Banka adını girin.'), findsNothing, reason: 'an edit clears the error');
    await _save(tester);
    expect(find.text('Anapara sıfırdan büyük olmalı.'), findsOneWidget);
    expect(repo.saved, isEmpty);
  });

  testWidgets('a failed save shakes the error box with a heavy haptic', (tester) async {
    final haptics = recordHaptics(tester);
    await _pump(tester);
    double box() => tester.getTopLeft(find.text('Banka adını girin.')).dx;

    /// The box's positions over the next shake, then where it comes to rest.
    Future<(List<double>, double)> track() async {
      final seen = <double>[];
      for (var i = 0; i < 16; i++) {
        await tester.pump(BirikimMotion.shake ~/ 12);
        if (find.text('Banka adını girin.').evaluate().isNotEmpty) seen.add(box());
      }
      await tester.pumpAndSettle();
      return (seen, box());
    }

    await tester.tap(find.text('Mevduatı kaydet'));
    var (seen, rest) = await track();
    final away = [for (final x in seen) (x - rest).abs()];
    expect(away.reduce(math.max), inInclusiveRange(1, 4));
    expect(haptics, ['HapticFeedbackType.heavyImpact']);

    // The same message again: it shakes again.
    await tester.tap(find.text('Mevduatı kaydet'));
    (seen, rest) = await track();
    expect(seen.any((x) => (x - rest).abs() > 1), isTrue);
    expect(haptics, hasLength(2));
  });

  testWidgets('saving a new deposit opens its detail', (tester) async {
    final repo = await _pump(tester);
    await _fill(tester);
    await tester.tap(find.text('181'));
    await tester.enterText(_field('Not (isteğe bağlı)'), 'Faiz aylık');
    await _save(tester);
    await _settleToast(tester, 'Mevduat eklendi.');

    final d = repo.saved.single;
    expect(
      (d.bank, d.principal, d.ratePct, d.termDays, d.note, d.startDate),
      ('Akbank', 150000.0, 42.0, 181, 'Faiz aylık', _today),
    );
    expect(find.textContaining(RegExp('^route:${Routes.holding}:h')), findsOneWidget);

    // Replaced, not pushed: back goes to where S4 was opened from.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Ana sayfa'), findsOneWidget);
  });

  testWidgets('editing keeps the terms and returns to the detail', (tester) async {
    final repo = await _pump(tester, editing: _deposit(termDays: 120));
    expect(find.text('Mevduatı düzenle'), findsOneWidget);
    expect(find.text('Akbank'), findsOneWidget);
    expect(find.text('120'), findsOneWidget);
    expect(find.text('15.08.2026'), findsOneWidget);
    expect(find.text('13.12.2026'), findsOneWidget);

    await tester.enterText(_field('Yıllık brüt faiz (%)'), '45');
    await _save(tester);
    await _settleToast(tester, 'Mevduat güncellendi.');

    final d = repo.saved.single;
    expect((d.id, d.ratePct, d.termDays), ('d1', 45.0, 120));
    expect(find.text('Ana sayfa'), findsOneWidget);
  });
}
