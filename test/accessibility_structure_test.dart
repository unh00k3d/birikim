import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';
import 'support/reading_order.dart';

Matcher get _heading => isSemantics(isHeader: true);

/// Pumps S4 (step 1) or the deposit form over a home page.
Future<void> pumpS4(WidgetTester tester, String route) async {
  tester.view
    ..physicalSize = const Size(800, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final portfolio = PortfolioViewModel(
    uid: 'local',
    portfolio: InMemoryPortfolioRepository(
      holdings: sampleHoldings,
      transactions: sampleTransactions,
    ),
    prices: FakePriceRepository(samplePrices()),
    inflation: FakeInflationRepository(syntheticTufe()),
    connectivity: FakeConnectivity(),
  );
  addTearDown(portfolio.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: portfolio,
      child: MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: const Scaffold(body: Text('Ana sayfa')),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (c) => switch (s.name) {
            Routes.addHolding => ChangeNotifierProvider(
              create: (_) => AddHoldingViewModel(portfolio: c.read<PortfolioViewModel>()),
              child: const AddHoldingScreen(),
            ),
            _ => ChangeNotifierProvider(
              create: (_) => DepositFormViewModel(
                uid: 'local',
                repository: InMemoryPortfolioRepository(),
                today: DateTime.utc(2026, 10, 21),
              ),
              child: const DepositFormScreen(),
            ),
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
}

/// The node named [label]; a placeholder, if any, follows on the next line.
SemanticsNode _textField(WidgetTester tester, String label) =>
    tester.getSemantics(find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}(\n|\$)')));

void main() {
  testWidgets('deposit fields are named by their labels, not their placeholders', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpS4(tester, Routes.depositForm);
    for (final label in ['Banka', 'Anapara (₺)', 'Yıllık brüt faiz (%)', 'Not (isteğe bağlı)']) {
      expect(_textField(tester, label), isSemantics(isTextField: true), reason: label);
    }
    // The visible label is not a separate stop.
    expect(
      find.semantics.byPredicate(
        (n) => n.label == 'Banka' && !n.getSemanticsData().flagsCollection.isTextField,
      ),
      findsNothing,
    );

    final chip = tester.getSemantics(find.bySemanticsLabel('92 gün'));
    expect(chip, isSemantics(isButton: true, isInMutuallyExclusiveGroup: true, isSelected: true));
    await tester.tap(find.text('Özel'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Özel vade')),
      isSemantics(isInMutuallyExclusiveGroup: true, isSelected: true),
    );
    expect(_textField(tester, 'Vade, gün sayısı'), isSemantics(isTextField: true));
    semantics.dispose();
  });

  testWidgets('the deposit summary reads "—" as hesaplanamadı', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpS4(tester, Routes.depositForm);
    final row = tester.getSemantics(find.bySemanticsLabel(RegExp('^Vade sonu değeri')));
    expect(row.label, contains('hesaplanamadı'));
    expect(row.label, isNot(contains('—')));
    semantics.dispose();
  });

  testWidgets('S4 names the step, marks its heading and announces step 2', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpS4(tester, Routes.addHolding);
    expect(find.bySemanticsLabel('Adım 1 / 2'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Varlık ekle')), _heading);
    expect(tester.getSemantics(find.bySemanticsLabel('Ne eklemek istersiniz?')), _heading);

    await tester.tap(find.text('Kripto'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), contains('Adım 2 / 2, Kripto'));
    expect(find.bySemanticsLabel('Adım 2 / 2'), findsOneWidget);
    expect(_textField(tester, 'Kripto ara'), isSemantics(isTextField: true));

    await tester.tap(find.text('←'));
    await tester.pumpAndSettle();
    expect(tester.takeAnnouncements().map((a) => a.message), contains('Adım 1 / 2'));
    semantics.dispose();
  });

  testWidgets('dashboard sections and groups are headings', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('Dağılım'));
    expect(tester.getSemantics(find.bySemanticsLabel('Dağılım')), _heading);
    await scrollTo(tester, find.text('ALTIN VE MADENLER'));
    expect(tester.getSemantics(find.bySemanticsLabel('Varlıklar')), _heading);
    // The group total is part of the heading, after the title, so it isn't
    // read first as a stray node of the group.
    final group = tester.getSemantics(find.bySemanticsLabel(RegExp('^ALTIN VE MADENLER')));
    expect(group, _heading);
    expect(group.label, matches(RegExp(r'^ALTIN VE MADENLER\n159\.030,00')));
    semantics.dispose();
  });

  testWidgets('a one-row group reads its heading before the row', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    await scrollTo(tester, find.text('ABD doları'));
    final heading = tester.getSemantics(find.bySemanticsLabel(RegExp('^DÖVİZ')));
    final row = tester.getSemantics(find.bySemanticsLabel(RegExp('^ABD doları')));
    expect(heading.label, isNot(contains('ABD doları')));
    expect(row.label, isNot(contains('DÖVİZ')));
    expect(heading.id, isNot(row.id));
    final order = <int>[];
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!.visitChildren((n) {
      void walk(SemanticsNode m) {
        if (m.id == heading.id || m.id == row.id) order.add(m.id);
        m.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      walk(n);
      return true;
    });
    expect(order, [heading.id, row.id]);
    semantics.dispose();
  });

  testWidgets('the wordmark is not merged into the price status chip', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    expect(find.bySemanticsLabel('Birikim'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Birikim\n')), findsNothing);
    semantics.dispose();
  });

  testWidgets('a holding row without a price reads hesaplanamadı, not "—"', (tester) async {
    final semantics = tester.ensureSemantics();
    final prices = samplePrices();
    await pumpDashboard(
      tester,
      prices: PriceSnapshot(
        prices: {...prices.prices}
          ..remove('ceyrek')
          ..remove('gram'),
        asOf: prices.asOf,
      ),
    );
    await scrollTo(tester, find.text('Çeyrek altın'));
    final row = tester.getSemantics(find.bySemanticsLabel(RegExp('^Çeyrek altın')));
    expect(row.label, contains('değer hesaplanamadı'));
    // The group total of an unpriced group is read the same way.
    final group = tester.getSemantics(find.bySemanticsLabel(RegExp('^ALTIN VE MADENLER')));
    expect(group.label, 'ALTIN VE MADENLER\nhesaplanamadı');
    expect(row.label, isNot(contains('—')));
    semantics.dispose();
  });

  testWidgets('S3 marks its headings and reads each stat as one stop', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h1');
    expect(tester.getSemantics(find.bySemanticsLabel('Altın ve madenler')), _heading);
    expect(tester.getSemantics(find.bySemanticsLabel('Çeyrek altın')), _heading);
    expect(tester.getSemantics(find.bySemanticsLabel('İşlemler')), _heading);

    final stat = tester.getSemantics(find.bySemanticsLabel(RegExp('^Birim fiyat')));
    expect(stat.label, contains('10.480,00'));
    semantics.dispose();
  });

  testWidgets('S3 reads the name before its figures', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h1');
    expectReadBefore(tester, 'Çeyrek altın', '6 adet elde');
    expectReadBefore(tester, 'İşlemler', 'Düzenlemek için dokunun');
    semantics.dispose();
  });

  testWidgets('S3 with one transaction reads the heading, then the row', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(
      tester,
      'h1',
      transactions: [
        PortfolioTransaction(
          id: 'a',
          holdingId: 'h1',
          date: DateTime.utc(2025, 3, 12),
          side: TxSide.buy,
          quantity: 2,
          price: 5000,
        ),
      ],
    );
    expectReadBefore(tester, 'İşlemler', 'Alış');
    final row = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Alış\n2 adet')));
    expect(row.label, isNot(contains('İşlemler')));
    expect(row.label, isNot(contains('Düzenlemek')));
    semantics.dispose();
  });

  testWidgets('S3 without sales reads "Satış yok", not hesaplanamadı', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h1');
    final stat = tester.getSemantics(find.bySemanticsLabel(RegExp('^Gerçekleşen')));
    expect(stat.label, isNot(contains('hesaplanamadı')));
    expect(stat.label, contains('Satış yok'));
    semantics.dispose();
  });

  testWidgets('the deposit header and maturity card read in visual order', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h5');
    expectReadBefore(tester, 'Akbank', 'Anapara');
    expectReadBefore(tester, 'Vadeye ilerleme', RegExp(r'(\d+ gün kaldı|Vadesi doldu)'));
    semantics.dispose();
  });

  testWidgets('the dashboard reads the wordmark before the price status', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpDashboard(tester);
    expectReadBefore(tester, 'Birikim', 'Fiyatlar');
    semantics.dispose();
  });

  testWidgets('the maturity bar reads as a progress value', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'h5');
    final bar = tester.getSemantics(find.bySemanticsLabel('Vadeye ilerleme').last);
    expect(bar.value, matches(RegExp(r'^%\d+, \d\d\.\d\d\.\d{4} – \d\d\.\d\d\.\d{4}$')));
    semantics.dispose();
  });
}
