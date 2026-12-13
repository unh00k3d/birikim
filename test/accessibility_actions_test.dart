import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_button.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';
import 'support/transaction_form_harness.dart';
import 'support/settings_harness.dart';

/// A button that TalkBack and Switch Access can press.
Matcher get _tappableButton => isSemantics(isButton: true, hasTapAction: true);

/// Remembers the deposits written through the form.
class _Repo extends InMemoryPortfolioRepository {
  final saved = <DepositHolding>[];

  @override
  Future<String> addDeposit(String uid, DepositHolding d) {
    saved.add(d);
    return super.addDeposit(uid, d);
  }
}

Future<_Repo> _pumpDepositForm(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(800, 1200)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    MaterialApp(
      theme: birikimTheme(Brightness.light),
      home: const Scaffold(body: Text('Ana sayfa')),
      onGenerateRoute: (s) => MaterialPageRoute(
        settings: s,
        builder: (_) => s.name == Routes.depositForm
            ? ChangeNotifierProvider(
                create: (_) => DepositFormViewModel(
                  uid: 'local',
                  repository: repo,
                  today: DateTime.utc(2026, 10, 21),
                ),
                child: const DepositFormScreen(),
              )
            : Scaffold(body: Text('route:${s.name}')),
      ),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(Routes.depositForm);
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('dashboard ↻, Ayarlar and Varlık ekle have a tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    for (final label in ['Fiyatları yenile', 'Ayarlar', 'Varlık ekle']) {
      expect(tester.getSemantics(find.bySemanticsLabel(label)), _tappableButton, reason: label);
    }

    tester.semantics.tap(find.semantics.byLabel('Ayarlar'));
    await tester.pumpAndSettle();
    expect(find.text('route:${Routes.settings}:null'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('dashboard holding rows are buttons that name their figures', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('Çeyrek altın'));
    final row = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Çeyrek altın, ')));
    expect(row, _tappableButton);
    expect(row.label, contains('değer '));
    expect(row.label, contains('getiri '));
    semantics.dispose();
  });

  testWidgets('S3 Geri and the transaction rows can be pressed', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await pumpHoldingDetail(tester, 'h1');
    expect(tester.getSemantics(find.bySemanticsLabel('Geri')), _tappableButton);

    final row = find.semantics.byPredicate((n) => _tapHint(n) == 'Düzenle');
    expect(row, findsAtLeast(1));
    tester.semantics.tap(row.first);
    await tester.pumpAndSettle();
    expect(h.pushed.single.name, Routes.transaction);
    semantics.dispose();
  });

  testWidgets('S5 Kaydet and Vazgeç have a tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpTransactionForm(
      tester,
      const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1'),
    );
    expect(tester.getSemantics(find.bySemanticsLabel('Kaydet')), _tappableButton);
    expect(tester.getSemantics(find.bySemanticsLabel('Vazgeç')), _tappableButton);
    expect(tester.getSemantics(find.bySemanticsLabel(RegExp('^Tarih '))), _tappableButton);

    tester.semantics.tap(find.semantics.byLabel('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text('Ana sayfa'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a disabled button offers no tap action', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: const Scaffold(body: BirikimButton(label: 'Kaydet', onPressed: null)),
      ),
    );
    final node = tester.getSemantics(find.bySemanticsLabel('Kaydet'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    semantics.dispose();
  });

  testWidgets('deposit term chips and save can be pressed from a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    final repo = await _pumpDepositForm(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp('^Başlangıç tarihi'))),
      _tappableButton,
    );

    final chip = find.semantics.byPredicate(
      (n) =>
          n.getSemanticsData().label.startsWith('181') &&
          n.getSemanticsData().flagsCollection.isButton,
    );
    expect(chip, findsOneWidget);
    tester.semantics.tap(chip);
    await tester.pump();
    expect(context(tester).preset, 181);

    await tester.enterText(find.byType(TextField).at(0), 'Akbank');
    await tester.enterText(find.byType(TextField).at(1), '150.000');
    await tester.enterText(find.byType(TextField).at(2), '42');
    await tester.pump();
    tester.semantics.tap(find.semantics.byLabel('Mevduatı kaydet'));
    await tester.pump();
    expect(repo.saved.single.termDays, 181);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    semantics.dispose();
  });

  testWidgets('settings unit rows are a selectable set without the ✓ glyph', (tester) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsRepository(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => PreferencesViewModel(settings),
        child: withSettingsDeps(
          MaterialApp(theme: birikimTheme(Brightness.light), home: const SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lira = tester.getSemantics(find.bySemanticsLabel(RegExp('^₺ Lira')));
    expect(
      lira,
      isSemantics(
        isButton: true,
        hasTapAction: true,
        isInMutuallyExclusiveGroup: true,
        hasSelectedState: true,
        isSelected: true,
      ),
    );
    expect(lira.label, isNot(contains('✓')));
    expect(
      tester.getSemantics(find.bySemanticsLabel(RegExp(r'^\$ Dolar'))),
      isSemantics(isInMutuallyExclusiveGroup: true, isSelected: false),
    );
    semantics.dispose();
  });
}

DepositFormViewModel context(WidgetTester tester) => Provider.of<DepositFormViewModel>(
  tester.element(find.byType(DepositFormScreen)),
  listen: false,
);

/// The name a screen reader gives the node's tap action, e.g. "Düzenle".
String? _tapHint(SemanticsNode n) {
  for (final id in n.getSemanticsData().customSemanticsActionIds ?? const <int>[]) {
    final a = CustomSemanticsAction.getAction(id);
    if (a?.action == SemanticsAction.tap) return a!.hint;
  }
  return null;
}
