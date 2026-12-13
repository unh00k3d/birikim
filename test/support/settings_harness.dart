// What S6 reads besides the preferences: the portfolio (Veri), the session
// and the account actions (Hesap), all backed by fakes.
import 'package:birikim/data/repositories/auth_repository.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/app_user.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/settings/account_view_model.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/shared/session_view_model.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'dashboard_harness.dart';
import 'fake_auth.dart';

/// Puts the S6 dependencies above [app]. Without [auth] the local user is
/// signed in (no Hesap section), as with the memory and sqlite backends.
Widget withSettingsDeps(
  Widget app, {
  AuthRepository? auth,
  PortfolioRepository? portfolio,
  FakePriceRepository? prices,
  TufeSeries? tufe,
  FakeConnectivity? connectivity,
}) {
  final repo =
      portfolio ??
      InMemoryPortfolioRepository(holdings: sampleHoldings, transactions: sampleTransactions);
  final authRepo = auth ?? FakeAuthRepository(restored: AppUser.local);
  return MultiProvider(
    providers: [
      Provider<AuthRepository>.value(value: authRepo),
      Provider<PortfolioRepository>.value(value: repo),
      ChangeNotifierProvider(create: (_) => SessionViewModel(authRepo)),
      ChangeNotifierProvider(
        create: (_) => PortfolioViewModel(
          uid: 'elif',
          portfolio: repo,
          prices: prices ?? FakePriceRepository(samplePrices()),
          inflation: FakeInflationRepository(tufe ?? syntheticTufe()),
          connectivity: connectivity ?? FakeConnectivity(),
        ),
      ),
      ChangeNotifierProvider(
        create: (c) => AccountViewModel(
          auth: authRepo,
          portfolio: repo,
          session: c.read<SessionViewModel>(),
          isOffline: () => c.read<PortfolioViewModel>().offline,
        ),
      ),
    ],
    child: app,
  );
}

/// Elif, signed in with email and password.
const elif = AppUser(uid: 'elif', displayName: 'Elif Yıldız', email: 'elif@ornek.com');

/// Sample prices fetched at [at].
PriceSnapshot pricesAt(DateTime at) => PriceSnapshot(prices: samplePrices().prices, asOf: at);
