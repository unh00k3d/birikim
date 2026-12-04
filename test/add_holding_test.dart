import 'package:birikim/core/format/tr_format.dart' as tr;
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/inflation_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/add_holding/add_holding_screen.dart';
import 'package:birikim/ui/add_holding/add_holding_view_model.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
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
    testWidgets('shows the question, the step caption and seven type cards', (tester) async {
      await _pumpS4(tester);
      expect(find.text('Ne eklemek istersiniz?'), findsOneWidget);
      expect(find.text('Varlık ekle'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      for (final s in [
        'Altın ve madenler',
        'Döviz',
        'Yatırım fonu',
        'Hisse senedi',
        'Kripto',
        'Vadeli mevduat',
        'TL nakit',
        'USD, EUR, GBP',
        'Elinizdeki Türk lirası',
      ]) {
        expect(find.text(s), findsOneWidget);
      }
      expect(find.text('›'), findsNWidgets(7));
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
      await tester.ensureVisible(find.text('TL nakit'));
      await tester.pumpAndSettle();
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

  group('S4 step 2 — instrument list', () {
    Future<_Opened> pumpType(WidgetTester tester, String type, {Brightness? brightness}) async {
      final opened = await _pumpS4(tester, brightness: brightness ?? Brightness.light);
      await tester.tap(find.text(type));
      await tester.pump();
      return opened;
    }

    testWidgets('gold lists every gold instrument with its sample price', (tester) async {
      await pumpType(tester, 'Altın ve madenler');
      expect(find.text('Altın ve madenler'), findsOneWidget); // now the title
      expect(find.text('2 / 2'), findsOneWidget);
      for (final s in [
        'Gram altın',
        'Çeyrek altın',
        'Yarım altın',
        'Tam altın',
        'Cumhuriyet altını',
        '22 ayar bilezik',
        'Gram gümüş',
        '6.410,00 ₺',
        '20.960,00 ₺',
        '78,40 ₺',
      ]) {
        expect(find.text(s), findsOneWidget);
      }
      expect(find.byType(TextField), findsNothing); // search is crypto only
      expect(find.textContaining('itibarıyla. Portföyde olanı seçerseniz'), findsOneWidget);
    });

    testWidgets('funds list popular TEFAS funds with 6-decimal prices', (tester) async {
      await pumpType(tester, 'Yatırım fonu');
      expect(find.text('Yatırım fonu'), findsOneWidget); // now the title
      for (final s in ['AFT', 'KLU', 'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text(tr.price(5.139677, decimals: 6)), findsOneWidget);
    });

    testWidgets('stocks list popular BIST shares with their names', (tester) async {
      await pumpType(tester, 'Hisse senedi');
      for (final s in ['ASELS', 'Aselsan', 'THYAO', 'Türk Hava Yolları', tr.tl(337)]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
    });

    testWidgets('choosing a fund opens S5 with its title for the new holding', (tester) async {
      final opened = await pumpType(tester, 'Yatırım fonu');
      await tester.tap(find.text('KLU'));
      await tester.pumpAndSettle();
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'fund:KLU');
      expect(args.holdingId, isNull);
      expect(args.title, 'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu');
    });

    testWidgets('held instruments show the quantity and the "Portföyde" chip', (tester) async {
      await pumpType(tester, 'Altın ve madenler');
      expect(find.text('15 gram elde'), findsOneWidget);
      expect(find.text('6 adet elde'), findsOneWidget);
      expect(find.text('Birim: adet'), findsNWidgets(3));
      expect(find.text('Portföyde'), findsNWidgets(2));
    });

    testWidgets('a held instrument opens S5 on the existing holding', (tester) async {
      final opened = await pumpType(tester, 'Altın ve madenler');
      await tester.tap(find.text('Çeyrek altın'));
      await tester.pumpAndSettle();
      expect(opened.route, Routes.transaction);
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'ceyrek');
      expect(args.holdingId, 'h1');
    });

    testWidgets('a new instrument opens S5 for a new holding', (tester) async {
      final opened = await pumpType(tester, 'Döviz');
      expect(find.text('Birim: EUR'), findsOneWidget);
      await tester.tap(find.text('Euro'));
      await tester.pumpAndSettle();
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'EUR');
      expect(args.holdingId, isNull);
    });

    testWidgets('crypto has a search field that filters by ticker or name', (tester) async {
      await pumpType(tester, 'Kripto');
      expect(find.text('Ara: BTC, Ethereum…'), findsOneWidget);
      expect(find.text('0,015 BTC elde'), findsOneWidget);
      expect(find.text('5.150.000,00 ₺'), findsOneWidget);
      expect(find.text('Avalanche'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'SOL');
      await tester.pump();
      expect(find.text('Solana'), findsOneWidget);
      expect(find.text('Bitcoin'), findsNothing);

      await tester.enterText(find.byType(TextField), 'ethereum');
      await tester.pump();
      expect(find.text('Ethereum'), findsOneWidget);
      expect(find.text('Solana'), findsNothing);
    });

    testWidgets('a search without matches says "Sonuç yok"', (tester) async {
      await pumpType(tester, 'Kripto');
      expect(find.text('Sonuç yok'), findsNothing);
      await tester.enterText(find.byType(TextField), 'doge');
      await tester.pump();
      expect(find.text('Sonuç yok'), findsOneWidget);
      expect(find.byType(BirikimListRow), findsNothing);
    });

    testWidgets('going back clears the search', (tester) async {
      await pumpType(tester, 'Kripto');
      await tester.enterText(find.byType(TextField), 'doge');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Geri'));
      await tester.pump();
      await tester.tap(find.text('Kripto'));
      await tester.pump();
      expect(find.text('Sonuç yok'), findsNothing);
      expect(find.text('Bitcoin'), findsOneWidget);
    });

    testWidgets('renders in the dark theme with the dark chip colours', (tester) async {
      await pumpType(tester, 'Kripto', brightness: Brightness.dark);
      final chip = tester.widget<Text>(find.text('Portföyde'));
      expect(chip.style!.color, BirikimColors.dark.goldTintInk);
    });
  });
}
