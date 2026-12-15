// Pumps the S2 dashboard with fakes for every repository, so widget tests
// run without platform channels, timers or bundled assets.
import 'dart:async';

import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/inflation_repository.dart';
import 'package:birikim/data/repositories/portfolio_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/dashboard/dashboard_screen.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeConnectivity implements Connectivity {
  FakeConnectivity({this.offline = false});

  bool offline;
  final _changes = StreamController<List<ConnectivityResult>>.broadcast();

  /// Reports a connection change, as the platform does: [results] (default
  /// none when [offline], else Wi-Fi).
  void change({required bool offline, List<ConnectivityResult>? results}) {
    this.offline = offline;
    _changes.add(results ?? _results);
  }

  List<ConnectivityResult> get _results => [
    offline ? ConnectivityResult.none : ConnectivityResult.wifi,
  ];

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => _results;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _changes.stream;
}

/// Returns [snapshot] at once, for both the cache and a refresh, unless
/// [cached] or [pending] say otherwise.
class FakePriceRepository implements PriceRepository {
  FakePriceRepository(this.snapshot, {PriceSnapshot? cached}) : cached = cached ?? snapshot;

  PriceSnapshot snapshot;

  /// What [loadCached] returns; defaults to [snapshot].
  final PriceSnapshot cached;

  /// When set, [refresh] waits for it instead of answering at once.
  Completer<PriceSnapshot>? pending;

  /// Number of [refresh] calls so far.
  int refreshCount = 0;

  /// The funds and stocks the last [refresh] was asked for.
  Set<String> lastListed = const {};

  /// What [fetchListed] answers from; defaults to [snapshot]'s prices.
  Map<String, double>? listedPrices;

  @override
  Future<PriceSnapshot> loadCached() async => cached;

  @override
  Future<PriceSnapshot> refresh({Set<String> listed = const {}}) async {
    refreshCount++;
    lastListed = listed;
    return pending?.future ?? snapshot;
  }

  @override
  Future<Map<String, ListedPrice>> fetchListed(Set<String> ids) async {
    final from = listedPrices ?? snapshot.prices;
    return {
      for (final id in ids)
        if (from[id] case final p?) id: ListedPrice(p, DateTime.utc(2026, 11, 20)),
    };
  }

  /// What [history] answers from: instrument id → `YYYY-MM-DD` → price.
  Map<String, Map<String, double>> histories = const {};

  /// Number of [history] calls so far.
  int historyReads = 0;

  /// When set, [history] throws it (a failed read).
  Object? historyError;

  @override
  Future<PriceHistory> history(String instrumentId, {DateTime? from}) async {
    historyReads++;
    if (historyError case final e?) throw e;
    return PriceHistory(instrumentId, histories[instrumentId] ?? const {});
  }

  /// What [priceOn] answers from: instrument id → day → price.
  Map<String, Map<DateTime, double>> pastPrices = const {};

  @override
  Future<DayPrice?> priceOn(String instrumentId, DateTime day) async {
    final p = pastPrices[instrumentId]?[day];
    return p == null ? null : (price: p, day: day);
  }

  /// Number of [syncHistory] calls so far, and the funds and stocks the
  /// last one was given and whether it included the catalogue.
  int historySyncs = 0;
  Set<String> historyListed = const {};
  bool historyCatalogue = true;

  /// When set, [syncHistory] waits for it before it ends.
  Completer<void>? historyPending;

  @override
  Future<void> syncHistory({Set<String> listed = const {}, bool catalogue = true}) async {
    historySyncs++;
    historyListed = listed;
    historyCatalogue = catalogue;
    await historyPending?.future;
  }
}

class FakeInflationRepository implements InflationRepository {
  FakeInflationRepository(this.series);

  final TufeSeries series;

  @override
  Stream<TufeSeries> watch() => Stream.value(series);
}

/// The sample prices, fetched just now.
PriceSnapshot samplePrices({Set<String> failed = const {}, Map<String, DateTime>? lastKnownAt}) =>
    PriceSnapshot(
      prices: SamplePriceRepository.prices,
      asOf: DateTime.now(),
      failed: failed,
      lastKnownAt: lastKnownAt ?? const {},
    );

/// Synthetic monthly TÜFE from [first] to Sep 2026, rising [monthly] a month.
TufeSeries syntheticTufe({String first = '2024-01', double monthly = 0.02}) {
  final m = <String, double>{};
  var y = int.parse(first.substring(0, 4)), mo = int.parse(first.substring(5));
  var v = 1000.0;
  while (y < 2026 || (y == 2026 && mo <= 9)) {
    m['$y-${mo.toString().padLeft(2, '0')}'] = v;
    v *= 1 + monthly;
    if (++mo > 12) (y, mo) = (y + 1, 1);
  }
  return TufeSeries(m);
}

/// Pumps [DashboardScreen] with the given portfolio (the design's sample by
/// default). Pass [settle] false while a refresh is held by
/// [FakePriceRepository.pending]. Named routes render a `route:<name>:<args>` text so tests can
/// check navigation.
Future<PortfolioViewModel> pumpDashboard(
  WidgetTester tester, {
  List<Holding>? holdings,
  List<PortfolioTransaction>? transactions,
  PortfolioRepository? portfolio,
  PriceSnapshot? prices,
  FakePriceRepository? priceRepository,
  TufeSeries? tufe,
  DisplayUnit unit = DisplayUnit.tryLira,
  Brightness brightness = Brightness.light,
  bool offline = false,
  FakeConnectivity? connectivity,
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({'unit': unit.code});
  final settings = SettingsRepository(await SharedPreferences.getInstance());
  final vm = PortfolioViewModel(
    uid: 'local',
    portfolio:
        portfolio ??
        InMemoryPortfolioRepository(
          holdings: holdings ?? sampleHoldings,
          transactions: transactions ?? sampleTransactions,
        ),
    prices: priceRepository ?? FakePriceRepository(prices ?? samplePrices()),
    inflation: FakeInflationRepository(tufe ?? syntheticTufe()),
    connectivity: connectivity ?? FakeConnectivity(offline: offline),
  );
  addTearDown(vm.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => PreferencesViewModel(settings)),
        ChangeNotifierProvider.value(value: vm),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: birikimTheme(brightness),
        home: const DashboardScreen(),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (_) => Scaffold(body: Text('route:${s.name}:${s.arguments}')),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  return vm;
}

/// Scrolls the dashboard until [finder] is built and visible.
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
  await tester.pumpAndSettle();
}
