// Pumps S5 over a home page with an in-memory portfolio, so widget tests can
// fill the form, save and check what was written and where the app went.
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/holding_detail/holding_detail_screen.dart';
import 'package:birikim/ui/transaction_form/transaction_form_screen.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// What a test needs after pumping S5.
class TransactionFormHarness {
  TransactionFormHarness(this.repository);

  final InMemoryPortfolioRepository repository;

  /// The latest lists the repository streamed.
  List<Holding> holdings = const [];
  List<PortfolioTransaction> transactions = const [];

  /// The transaction S5 asked S3 to flash on its way back.
  String? flashTransactionId;

  List<PortfolioTransaction> transactionsOf(String holdingId) =>
      transactions.where((t) => t.holdingId == holdingId).toList();
}

/// Pumps S5 with [args] over a "Ana sayfa" home page, on the sample portfolio
/// (or [holdings] / [transactions]) and the sample prices, or [livePrices]
/// when given: changing its value acts like a price refresh. [priceDays] are
/// the days fund and stock prices are for. [offline] says whether the
/// device is offline; changing it acts like a connection change.
/// [pastPriceOn] answers past-date price lookups. S3 renders as the
/// text `S3:<holdingId>` and records the row it should flash.
Future<TransactionFormHarness> pumpTransactionForm(
  WidgetTester tester,
  TransactionFormArgs args, {
  List<Holding>? holdings,
  List<PortfolioTransaction>? transactions,
  Brightness brightness = Brightness.light,
  Size size = const Size(400, 900),
  ValueNotifier<Map<String, double>>? livePrices,
  Map<String, DateTime> priceDays = const {},
  ValueNotifier<bool>? offline,
  InMemoryPortfolioRepository? repository,
  Future<DayPrice?> Function(String instrumentId, DateTime day)? pastPriceOn,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final repo =
      repository ??
      InMemoryPortfolioRepository(
        holdings: holdings ?? sampleHoldings,
        transactions: transactions ?? sampleTransactions,
      );
  final h = TransactionFormHarness(repo);
  final subs = [
    repo.watchHoldings('local').listen((l) => h.holdings = l),
    repo.watchTransactions('local').listen((l) => h.transactions = l),
  ];
  addTearDown(() {
    for (final s in subs) {
      s.cancel();
    }
  });
  await tester.pump();

  await tester.pumpWidget(
    MaterialApp(
      theme: birikimTheme(brightness),
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Scaffold(body: Text('Ana sayfa')),
      onGenerateRoute: (s) => MaterialPageRoute(
        settings: s,
        builder: (_) {
          if (s.name != Routes.transaction) {
            final s3 = s.arguments! as HoldingDetailArgs;
            h.flashTransactionId = s3.flashTransactionId;
            return Scaffold(body: Text('S3:${s3.holdingId}'));
          }
          final a = s.arguments! as TransactionFormArgs;
          return ChangeNotifierProvider(
            create: (_) => TransactionFormViewModel(
              uid: 'local',
              args: a,
              repository: repo,
              existing: a.holdingId == null ? const [] : h.transactionsOf(a.holdingId!),
              marketPriceOn: (id, _) => (livePrices?.value ?? SamplePriceRepository.prices)[id],
              priceDayOf: (id) => priceDays[id],
              prices: Listenable.merge([livePrices, offline]),
              isOffline: offline == null ? null : () => offline.value,
              pastPriceOn: pastPriceOn,
            ),
            child: const TransactionFormScreen(),
          );
        },
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(Routes.transaction, arguments: args);
  await tester.pumpAndSettle();
  return h;
}

/// Types [text] into the S5 field labelled [label] ("Miktar (adet)", "Not"…).
Future<void> enterField(WidgetTester tester, String label, String text) async {
  final field = find.descendant(
    of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
    matching: find.byType(TextField),
  );
  await tester.enterText(field, text);
  await tester.pump();
}

/// Taps "Kaydet" and lets the save, navigation and toast finish.
Future<void> tapSave(WidgetTester tester) async {
  await tester.tap(find.text('Kaydet'));
  await tester.pumpAndSettle();
}

/// Lets the 2.6 s toast run out, so no timer is left pending.
Future<void> waitForToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}
