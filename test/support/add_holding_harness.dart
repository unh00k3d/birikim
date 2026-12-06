// Pumps S4 (and the deposit form it opens) over a home page, with the sample
// portfolio, fake prices and a fund/stock catalog the test controls.
import 'dart:async';

import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/listed_catalog_repository.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'dashboard_harness.dart';

/// A catalog the test controls: [fundList] answers once [fundsGate]
/// completes (at once when null); [closes] holds the known tickers.
class FakeListedCatalog implements ListedCatalogRepository {
  FakeListedCatalog({this.fundList = const [], this.closes = const {}});

  List<FundInfo> fundList;
  final Map<String, ListedPrice> closes;
  Completer<void>? fundsGate;
  bool fundsFail = false, stocksFail = false;
  int fundLoads = 0;
  final lookups = <String>[];

  /// Delays every ticker check until completed.
  Completer<void>? stockGate;

  @override
  Future<List<FundInfo>> funds() async {
    fundLoads++;
    await fundsGate?.future;
    if (fundsFail) throw Exception('offline');
    return fundList;
  }

  @override
  Future<ListedPrice?> stockClose(String ticker) async {
    lookups.add(ticker);
    await stockGate?.future;
    if (stocksFail) throw Exception('offline');
    return closes[ticker];
  }
}

/// Pumps [route] (S4 or the deposit form) over an "Ana sayfa" home page, on
/// the sample portfolio and sample prices. [catalog] answers the fund and
/// stock search. Other routes render `route:<name>`.
Future<void> pumpAddHolding(
  WidgetTester tester, {
  String route = Routes.addHolding,
  ListedCatalogRepository? catalog,
  Brightness brightness = Brightness.light,
}) async {
  final portfolio = PortfolioViewModel(
    uid: 'local',
    portfolio: InMemoryPortfolioRepository(
      holdings: sampleHoldings,
      transactions: sampleTransactions,
    ),
    prices: FakePriceRepository(samplePrices(failed: {'gram'})),
    inflation: FakeInflationRepository(syntheticTufe()),
    connectivity: FakeConnectivity(),
  );
  addTearDown(portfolio.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: portfolio,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: birikimTheme(brightness),
        home: const Scaffold(body: Text('Ana sayfa')),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (c) => switch (s.name) {
            Routes.addHolding => ChangeNotifierProvider(
              create: (_) =>
                  AddHoldingViewModel(portfolio: c.read<PortfolioViewModel>(), catalog: catalog),
              child: const AddHoldingScreen(),
            ),
            Routes.depositForm => ChangeNotifierProvider(
              create: (_) => DepositFormViewModel(
                uid: 'local',
                repository: InMemoryPortfolioRepository(),
                today: DateTime.utc(2026, 10, 21),
              ),
              child: const DepositFormScreen(),
            ),
            _ => Scaffold(body: Text('route:${s.name}')),
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
}

/// Types [text] into the S4 search field and lets the search run.
Future<void> searchS4(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.pump(AddHoldingViewModel.searchDelay);
  await tester.pump();
}
