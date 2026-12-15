// Pumps S3 over a home page with an in-memory portfolio and fake prices, so
// widget tests can check the figures and where each action leads.
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/holding_detail/holding_detail_screen.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_harness.dart';
import 'prototype_tufe.dart';

/// Records the calls S3 makes, on top of the in-memory store.
class RecordingPortfolioRepository extends InMemoryPortfolioRepository {
  RecordingPortfolioRepository({super.holdings, super.transactions});

  final deletedHoldings = <String>[];

  @override
  Future<void> deleteHolding(String uid, String holdingId) {
    deletedHoldings.add(holdingId);
    return super.deleteHolding(uid, holdingId);
  }
}

/// What a test needs after pumping S3.
class HoldingDetailHarness {
  HoldingDetailHarness(this.repository, this.portfolio);

  final RecordingPortfolioRepository repository;
  final PortfolioViewModel portfolio;

  /// Routes pushed from S3, with their arguments.
  final pushed = <RouteSettings>[];
}

/// Pumps S3 of [holdingId] over an "Ana sayfa" home page, on the sample
/// portfolio (or [holdings] / [transactions]), the sample prices and the
/// prototype's TÜFE, with the stored daily prices in [histories]. [routeArgs] replaces the plain holding id as the route
/// argument. Other routes render `route:<name>`.
Future<HoldingDetailHarness> pumpHoldingDetail(
  WidgetTester tester,
  String holdingId, {
  Object? routeArgs,
  List<Holding>? holdings,
  List<PortfolioTransaction>? transactions,
  PriceSnapshot? prices,
  Map<String, Map<String, double>> histories = const {},
  TufeSeries? tufe,
  DisplayUnit unit = DisplayUnit.tryLira,
  Brightness brightness = Brightness.light,
  Size size = const Size(400, 1400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({'unit': unit.code});
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  final repo = RecordingPortfolioRepository(
    holdings: holdings ?? sampleHoldings,
    transactions: transactions ?? sampleTransactions,
  );
  final vm = PortfolioViewModel(
    uid: 'local',
    portfolio: repo,
    prices: FakePriceRepository(prices ?? samplePrices())..histories = histories,
    inflation: FakeInflationRepository(tufe ?? prototypeTufe()),
    connectivity: FakeConnectivity(),
  );
  addTearDown(vm.dispose);
  final h = HoldingDetailHarness(repo, vm);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PreferencesViewModel(settings)),
        ChangeNotifierProvider.value(value: vm),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: birikimTheme(brightness),
        home: const Scaffold(body: Text('Ana sayfa')),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (_) {
            if (s.name == Routes.holding) {
              return HoldingDetailScreen.fromArgs(s.arguments);
            }
            h.pushed.add(s);
            return Scaffold(body: Text('route:${s.name}'));
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(Routes.holding, arguments: routeArgs ?? holdingId);
  await tester.pumpAndSettle();
  return h;
}

/// Scrolls S3 until [finder] is built and visible.
Future<void> scrollDetailTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}
