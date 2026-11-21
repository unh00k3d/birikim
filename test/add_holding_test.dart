import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/inflation_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Online implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [ConnectivityResult.wifi];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => const Stream.empty();
}

class _NoTufe implements InflationRepository {
  @override
  Stream<TufeSeries> watch() => Stream.value(TufeSeries.empty);
}

/// The route S4 replaced itself with, and its arguments.
class _Opened {
  String? route;
  Object? arguments;
}

/// Pumps S4 over a home page, with the sample portfolio and sample prices.
Future<_Opened> _pumpS4(WidgetTester tester, {Brightness brightness = Brightness.light}) async {
  final opened = _Opened();
  final portfolio = PortfolioViewModel(
    uid: 'local',
    portfolio: InMemoryPortfolioRepository(
      holdings: sampleHoldings,
      transactions: sampleTransactions,
    ),
    prices: SamplePriceRepository(),
    inflation: _NoTufe(),
    connectivity: _Online(),
  );
  addTearDown(portfolio.dispose);

  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: portfolio,
      child: MaterialApp(
        theme: birikimTheme(brightness),
        home: const Scaffold(body: Text('Ana sayfa')),
        onGenerateRoute: (s) => MaterialPageRoute(
          settings: s,
          builder: (c) {
            if (s.name == Routes.addHolding) {
              return ChangeNotifierProvider(
                create: (_) => AddHoldingViewModel(portfolio: c.read<PortfolioViewModel>()),
                child: const AddHoldingScreen(),
              );
            }
            opened
              ..route = s.name
              ..arguments = s.arguments;
            return Text('Açıldı: ${s.name}');
          },
        ),
      ),
    ),
  );
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(Routes.addHolding);
  // Sample prices "load" for 600 ms.
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 1));
  return opened;
}

void main() {
  group('S4 step 1 — asset type', () {
    testWidgets('shows the question, the step caption and five type cards', (tester) async {
      await _pumpS4(tester);
      expect(find.text('Ne eklemek istersiniz?'), findsOneWidget);
      expect(find.text('Varlık ekle'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      for (final s in [
        'Altın ve madenler',
        'Döviz',
        'Kripto',
        'Vadeli mevduat',
        'TL nakit',
        'USD, EUR, GBP',
        'Elinizdeki Türk lirası',
      ]) {
        expect(find.text(s), findsOneWidget);
      }
      expect(find.text('›'), findsNWidgets(5));
    });

    testWidgets('a market type moves to step 2, and back returns to step 1', (tester) async {
      await _pumpS4(tester);
      await tester.tap(find.text('Altın ve madenler'));
      await tester.pump();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('Ne eklemek istersiniz?'), findsNothing);
      expect(find.text('Gram altın'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Geri'));
      await tester.pump();
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('Ne eklemek istersiniz?'), findsOneWidget);
    });

    testWidgets('system back on step 2 returns to step 1 instead of leaving S4', (tester) async {
      await _pumpS4(tester);
      await tester.tap(find.text('Döviz'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Ne eklemek istersiniz?'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Ana sayfa'), findsOneWidget);
    });

    testWidgets('deposit opens the deposit form', (tester) async {
      final opened = await _pumpS4(tester);
      await tester.tap(find.text('Vadeli mevduat'));
      await tester.pumpAndSettle();
      expect(opened.route, Routes.depositForm);
      expect(opened.arguments, isNull);
    });

    testWidgets('TL cash opens S5 on the existing cash holding', (tester) async {
      final opened = await _pumpS4(tester);
      await tester.tap(find.text('TL nakit'));
      await tester.pumpAndSettle();
      expect(opened.route, Routes.transaction);
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'TRY');
      expect(args.holdingId, 'h6');
    });

    testWidgets('renders in the dark theme', (tester) async {
      await _pumpS4(tester, brightness: Brightness.dark);
      final title = tester.widget<Text>(find.text('Ne eklemek istersiniz?'));
      expect(title.style!.color, BirikimColors.dark.ink);
    });
  });
}
