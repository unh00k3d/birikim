import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/app_config.dart';
import 'core/routing/routes.dart';
import 'core/theme/birikim_theme.dart';
import 'data/local/app_database.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/firebase_auth_repository.dart';
import 'data/repositories/firestore_inflation_repository.dart';
import 'data/repositories/firestore_portfolio_repository.dart';
import 'data/repositories/in_memory_portfolio_repository.dart';
import 'data/repositories/inflation_repository.dart';
import 'data/repositories/listed_catalog_repository.dart';
import 'data/repositories/local_data_import.dart';
import 'data/repositories/live_price_repository.dart';
import 'data/repositories/portfolio_repository.dart';
import 'data/repositories/price_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/sqlite_portfolio_repository.dart';
import 'data/sample/sample_portfolio.dart';
import 'domain/models/holding.dart';
import 'ui/add_holding/add_holding_screen.dart';
import 'ui/add_holding/add_holding_view_model.dart';
import 'ui/add_holding/deposit_form_screen.dart';
import 'ui/add_holding/deposit_form_view_model.dart';
import 'ui/auth/auth_gate.dart';
import 'ui/dashboard/dashboard_screen.dart';
import 'ui/holding_detail/holding_detail_screen.dart';
import 'ui/settings/account_view_model.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/shared/birikim_toast.dart';
import 'ui/shared/portfolio_view_model.dart';
import 'ui/shared/preferences_view_model.dart';
import 'ui/shared/session_view_model.dart';
import 'ui/transaction_form/transaction_form_screen.dart';
import 'ui/transaction_form/transaction_form_view_model.dart';

/// Root widget: wires repositories and app-level ViewModels (Provider), theme,
/// Turkish locale and routes. Which implementation backs each repository
/// depends on the stage (AppConfig). See docs/05-architecture.md.
class BirikimApp extends StatelessWidget {
  BirikimApp({
    super.key,
    required this.settings,
    this.db,
    Backend? backend,
    PriceMode? prices,
    this.auth,
  }) : backend = backend ?? AppConfig.backend,
       prices = prices ?? AppConfig.prices;

  final SettingsRepository settings;

  /// sqflite: needed by every backend except memory.
  final AppDatabase? db;

  /// From [AppConfig] unless a test pins them.
  final Backend backend;
  final PriceMode prices;

  /// Replaces the backend's [AuthRepository], so tests can sign in and out
  /// without Firebase.
  final AuthRepository? auth;

  @override
  Widget build(BuildContext context) {
    final firebase = backend == Backend.firebase;
    return MultiProvider(
      providers: [
        Provider<AuthRepository>(
          create: (_) => auth ?? (firebase ? FirebaseAuthRepository() : LocalAuthRepository()),
        ),
        Provider<PortfolioRepository>(
          create: (_) => switch (backend) {
            Backend.firebase => FirestorePortfolioRepository(),
            Backend.sqlite =>
              AppConfig.seedSampleIntoSqlite
                  ? SqlitePortfolioRepository(
                      db!,
                      seedHoldings: sampleHoldings,
                      seedTransactions: sampleTransactions,
                    )
                  : SqlitePortfolioRepository(db!),
            Backend.memory =>
              AppConfig.seedSample
                  ? InMemoryPortfolioRepository(
                      holdings: sampleHoldings,
                      transactions: sampleTransactions,
                    )
                  : InMemoryPortfolioRepository(),
          },
        ),
        // The first sign-in moves a portfolio kept on the device without an
        // account (the earlier sqflite default) into the account.
        Provider<LocalDataImport?>(
          create: (c) => firebase && db != null
              ? LocalDataImport(
                  device: SqlitePortfolioRepository(db!),
                  account: c.read<PortfolioRepository>(),
                )
              : null,
        ),
        Provider<InflationRepository>(
          create: (_) => firebase ? FirestoreInflationRepository() : AssetInflationRepository(),
        ),
        Provider<PriceRepository>(
          create: (_) => switch (prices) {
            PriceMode.sample => SamplePriceRepository(),
            PriceMode.live => LivePriceRepository(
              db: db,
              sharedCache: firebase ? FirebaseFirestore.instance : null,
            ),
          },
        ),
        Provider<ListedCatalogRepository>(
          create: (_) => switch (prices) {
            PriceMode.sample => SampleListedCatalog(),
            PriceMode.live => LiveListedCatalog(db: db),
          },
        ),
        ChangeNotifierProvider(create: (_) => PreferencesViewModel(settings)),
        ChangeNotifierProvider(create: (c) => SessionViewModel(c.read<AuthRepository>())),
      ],
      child: const _SessionScope(),
    );
  }
}

/// Rebuilds the app per signed-in user, so PortfolioViewModel is scoped to
/// one uid and the navigation stack resets on sign-in / sign-out.
class _SessionScope extends StatelessWidget {
  const _SessionScope();

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionViewModel>();
    final uid = session.user?.uid;
    const app = _MaterialApp();
    if (uid == null) return app;
    return ChangeNotifierProvider(
      key: ValueKey(uid),
      create: (c) => PortfolioViewModel(
        uid: uid,
        portfolio: c.read<PortfolioRepository>(),
        prices: c.read<PriceRepository>(),
        inflation: c.read<InflationRepository>(),
        localImport: c.read<LocalDataImport?>(),
      ),
      child: app,
    );
  }
}

/// Ends a toast when the user leaves the screen it was shown on.
final _toastObserver = ToastRouteObserver();

class _MaterialApp extends StatelessWidget {
  const _MaterialApp();

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesViewModel>();
    return MaterialApp(
      title: 'Birikim',
      debugShowCheckedModeBanner: false,
      theme: birikimTheme(Brightness.light),
      darkTheme: birikimTheme(Brightness.dark),
      themeMode: prefs.themeMode,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // The bar icons follow the theme shown, which can differ from the
      // system's when the user picked Açık or Koyu.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: birikimSystemBars(Theme.of(context).brightness),
        child: child!,
      ),
      home: const AuthGate(home: DashboardScreen()),
      navigatorObservers: [_toastObserver],
      onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: (c) => _route(c, s)),
    );
  }

  Widget _route(BuildContext c, RouteSettings s) {
    final uid = c.read<SessionViewModel>().user!.uid;
    return switch (s.name) {
      Routes.holding => HoldingDetailScreen.fromArgs(s.arguments),
      Routes.addHolding => ChangeNotifierProvider(
        create: (_) => AddHoldingViewModel(
          portfolio: c.read<PortfolioViewModel>(),
          catalog: c.read<ListedCatalogRepository>(),
        ),
        child: const AddHoldingScreen(),
      ),
      Routes.depositForm => ChangeNotifierProvider(
        create: (_) => DepositFormViewModel(
          uid: uid,
          repository: c.read<PortfolioRepository>(),
          editing: s.arguments as DepositHolding?,
        ),
        child: const DepositFormScreen(),
      ),
      Routes.transaction => ChangeNotifierProvider(
        create: (_) {
          final args = s.arguments as TransactionFormArgs;
          final portfolio = c.read<PortfolioViewModel>();
          return TransactionFormViewModel(
            uid: uid,
            args: args,
            repository: c.read<PortfolioRepository>(),
            existing: args.holdingId == null ? const [] : portfolio.transactionsOf(args.holdingId!),
            marketPriceOn: (id, day) => portfolio.priceSnapshot[id],
            priceDayOf: (id) => portfolio.priceSnapshot.priceDays[id],
            prices: portfolio,
            isOffline: () => portfolio.offline,
            pastPriceOn: portfolio.prices.priceOn,
            cachedPriceAt: (id) {
              final snap = portfolio.priceSnapshot;
              return snap.lastKnownAt[id] ?? (portfolio.offline ? snap.asOf : null);
            },
          );
        },
        child: const TransactionFormScreen(),
      ),
      Routes.settings => ChangeNotifierProvider(
        create: (_) => AccountViewModel(
          auth: c.read<AuthRepository>(),
          portfolio: c.read<PortfolioRepository>(),
          session: c.read<SessionViewModel>(),
          isOffline: () => c.read<PortfolioViewModel>().offline,
        ),
        child: const SettingsScreen(),
      ),
      _ => const DashboardScreen(),
    };
  }
}
