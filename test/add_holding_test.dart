import 'dart:async';

import 'package:birikim/core/format/tr_format.dart' as tr;
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/repositories/inflation_repository.dart';
import 'package:birikim/data/repositories/listed_catalog_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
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

/// A catalog the test controls: [fundList] answers once [fundsGate]
/// completes (at once when null); [closes] holds the known tickers.
class _FakeCatalog implements ListedCatalogRepository {
  _FakeCatalog({this.fundList = const [], this.closes = const {}});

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
/// [catalog] answers the fund and stock search (the sample one by default).
Future<_Opened> _pumpS4(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  ListedCatalogRepository? catalog,
}) async {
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
                create: (_) =>
                    AddHoldingViewModel(portfolio: c.read<PortfolioViewModel>(), catalog: catalog),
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
      await tester.ensureVisible(find.text('KLU'));
      await tester.pumpAndSettle();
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

  testWidgets('the search field is its own node, not the list around it', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpS4(tester);
    await tester.tap(find.text('Kripto'));
    await tester.pumpAndSettle();
    final field = tester.getSemantics(find.byType(TextField));
    expect(field.label, contains('Kripto ara'));
    expect(field.label, isNot(contains('Bitcoin')));
    expect(field.childrenCount, 0);
    expect(field.rect.height, lessThan(BirikimSize.input));
    semantics.dispose();
  });

  group('S4 — fund and stock search', () {
    Future<_Opened> pumpSearch(WidgetTester tester, String type, _FakeCatalog catalog) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final opened = await _pumpS4(tester, catalog: catalog);
      await tester.tap(find.text(type));
      await tester.pump();
      return opened;
    }

    Future<void> search(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.pump(AddHoldingViewModel.searchDelay);
      await tester.pump();
    }

    // 40 "Portföy" funds plus two popular ones, and AKP whose name doesn't
    // contain the query but whose code starts with it.
    final funds = [
      for (var n = 1; n <= 40; n++)
        FundInfo(code: 'Z${n.toString().padLeft(2, '0')}', title: 'Örnek Portföy Fon $n'),
      const FundInfo(code: 'KLU', title: 'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu'),
      const FundInfo(code: 'AFT', title: 'Ak Portföy Yeni Teknolojiler Yabancı Hisse Senedi Fonu'),
      const FundInfo(code: 'GAK', title: 'Garanti Yatırım Akıllı Fon'),
      const FundInfo(code: 'AKP', title: 'Başka Bir Fon'),
      const FundInfo(code: 'AK', title: 'Kısa Kodlu Fon'),
    ];

    testWidgets('the fund field asks for a code or name', (tester) async {
      await pumpSearch(tester, 'Yatırım fonu', _FakeCatalog(fundList: funds));
      expect(find.text('Ara: fon kodu veya adı'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Fon ara')), findsOneWidget);
      expect(
        find.text(
          'Fon fiyatları günde bir kez yayımlanır. '
          'Portföyde olanı seçerseniz mevcut varlığa işlem eklenir.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('fund search covers the whole list, at most 30 rows, priced', (tester) async {
      await pumpSearch(tester, 'Yatırım fonu', _FakeCatalog(fundList: funds));
      await search(tester, 'portföy');
      expect(find.byType(BirikimListRow), findsNWidgets(AddHoldingViewModel.maxFundResults));
      expect(find.text('Z01'), findsOneWidget);
      expect(find.text('Sonuç yok'), findsNothing);

      await search(tester, 'kuveyt');
      expect(find.byType(BirikimListRow), findsOneWidget);
      expect(find.text('KLU'), findsOneWidget);
      expect(find.text(tr.price(5.139677, decimals: 6)), findsOneWidget);
    });

    testWidgets('a code prefix comes before a name match, shortest code first', (tester) async {
      await pumpSearch(tester, 'Yatırım fonu', _FakeCatalog(fundList: funds));
      await search(tester, 'ak');
      final titles = tester
          .widgetList<BirikimListRow>(find.byType(BirikimListRow))
          .map((r) => r.title)
          .toList();
      expect(titles.take(2), ['AK', 'AKP']);
      // Names containing "ak" ("Ak Portföy", "Garanti Yatırım") follow.
      expect(titles.sublist(2), containsAll(['AFT', 'GAK']));
    });

    testWidgets('a fund chosen from the search opens S5 with its id and title', (tester) async {
      final opened = await pumpSearch(tester, 'Yatırım fonu', _FakeCatalog(fundList: funds));
      await search(tester, 'gak');
      await tester.tap(find.text('GAK'));
      await tester.pumpAndSettle();
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'fund:GAK');
      expect(args.title, 'Garanti Yatırım Akıllı Fon');
    });

    testWidgets('the fund list loading and failing have their own line', (tester) async {
      final catalog = _FakeCatalog(fundList: funds)..fundsGate = Completer();
      await pumpSearch(tester, 'Yatırım fonu', catalog);
      await search(tester, 'zzz');
      expect(find.text('Fon listesi yükleniyor…'), findsOneWidget);
      expect(find.text('Sonuç yok'), findsNothing);
      final status = tester.getSemantics(find.text('Fon listesi yükleniyor…'));
      expect(status.flagsCollection.isLiveRegion, isTrue);

      catalog.fundsFail = true;
      catalog.fundsGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('Fon listesi alınamadı. Popüler fonlar arasında arandı.'), findsOneWidget);
      expect(find.text('Fon listesi yükleniyor…'), findsNothing);

      // The next keystroke tries again; a match in the list then shows.
      catalog
        ..fundsFail = false
        ..fundsGate = null;
      await search(tester, 'z0');
      expect(catalog.fundLoads, 2);
      expect(find.textContaining('alınamadı'), findsNothing);
      expect(find.byType(BirikimListRow), findsNWidgets(9));
    });

    testWidgets('lower-case codes with an i match, and so do dotless names', (tester) async {
      await pumpSearch(
        tester,
        'Yatırım fonu',
        _FakeCatalog(
          fundList: [
            ...funds,
            const FundInfo(code: 'IPB', title: 'İstanbul Portföy Birinci Değişken Fon'),
            const FundInfo(code: 'IJZ', title: 'Işık Portföy Fonu'),
          ],
        ),
      );
      await search(tester, 'ipb');
      expect(find.text('IPB'), findsOneWidget);
      await search(tester, 'istanbul');
      expect(find.text('IPB'), findsOneWidget);
      await search(tester, 'işık');
      expect(find.text('IJZ'), findsOneWidget);
    });

    testWidgets('a fund search with no match says "Sonuç yok"', (tester) async {
      await pumpSearch(tester, 'Yatırım fonu', _FakeCatalog(fundList: funds));
      await search(tester, 'qqqq');
      expect(find.text('Sonuç yok'), findsOneWidget);
      expect(find.byType(BirikimListRow), findsNothing);
    });

    final sahol = ListedPrice(95.4, DateTime.utc(2026, 11, 20));

    testWidgets('a ticker outside the popular list is checked and listed', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol});
      final opened = await pumpSearch(tester, 'Hisse senedi', catalog);
      expect(find.text('Hisse kodu, ör. ASELS'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Hisse ara')), findsOneWidget);
      expect(
        find.text(
          'Hisse fiyatları son seansın kapanışıdır. '
          'Portföyde olanı seçerseniz mevcut varlığa işlem eklenir.',
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'sahol');
      await tester.pump();
      await tester.pump(AddHoldingViewModel.searchDelay);
      await tester.pump();
      expect(catalog.lookups, ['SAHOL']);
      expect(find.text('SAHOL aranıyor…'), findsNothing);
      expect(find.text('SAHOL'), findsOneWidget);
      expect(find.text(tr.price(95.4)), findsOneWidget);

      await tester.tap(find.text('SAHOL'));
      await tester.pumpAndSettle();
      final args = opened.arguments! as TransactionFormArgs;
      expect(args.instrumentId, 'stock:SAHOL');
      expect(args.holdingId, isNull);
    });

    testWidgets('an unknown ticker says "Bulunamadı"', (tester) async {
      await pumpSearch(tester, 'Hisse senedi', _FakeCatalog());
      await search(tester, 'xyzqw');
      expect(find.text('Bulunamadı: XYZQW'), findsOneWidget);
      expect(find.text('Sonuç yok'), findsNothing);
      expect(find.byType(BirikimListRow), findsNothing);
    });

    testWidgets('a failed check asks for the connection, never "Bulunamadı"', (tester) async {
      await pumpSearch(tester, 'Hisse senedi', _FakeCatalog()..stocksFail = true);
      await search(tester, 'SAHOL');
      expect(find.text('Hisse kontrol edilemedi. Bağlantınızı kontrol edin.'), findsOneWidget);
      expect(find.textContaining('Bulunamadı'), findsNothing);
      expect(find.text('Sonuç yok'), findsNothing);
    });

    testWidgets('typing on drops a check still running', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol, 'SAHO': sahol})
        ..stockGate = Completer();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      await search(tester, 'SAHO');
      expect(catalog.lookups, ['SAHO']);
      await tester.enterText(find.byType(TextField), 'SAHOLX');
      await tester.pump();
      catalog.stockGate!.complete();
      await tester.pump();
      // The stale "SAHO" answer is not shown.
      expect(find.text('SAHO'), findsNothing);
      expect(find.textContaining('Bulunamadı'), findsNothing);
      await tester.pump(AddHoldingViewModel.searchDelay);
      await tester.pump();
      expect(catalog.lookups, ['SAHO', 'SAHOLX']);
      expect(find.text('Bulunamadı: SAHOLX'), findsOneWidget);
    });

    testWidgets('popular tickers typed in lower case are found without a check', (tester) async {
      final catalog = _FakeCatalog();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      for (final (typed, ticker) in [('bimas', 'BIMAS'), ('sise', 'SISE'), ('thyao', 'THYAO')]) {
        await search(tester, typed);
        expect(find.text(ticker), findsOneWidget, reason: typed);
        expect(find.text('Sonuç yok'), findsNothing, reason: typed);
        expect(find.textContaining('Bulunamadı'), findsNothing, reason: typed);
      }
      expect(catalog.lookups, isEmpty);
    });

    testWidgets('a popular share matched by name is not checked', (tester) async {
      final catalog = _FakeCatalog();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      await search(tester, 'aselsan');
      expect(find.text('ASELS'), findsOneWidget);
      expect(find.textContaining('Bulunamadı'), findsNothing);
      await search(tester, 'ASELS');
      expect(catalog.lookups, isEmpty);
    });

    testWidgets('the status line changes once per search, not per keystroke', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol})..stockGate = Completer();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      for (final typed in ['SAH', 'SAHO', 'SAHOL']) {
        await tester.enterText(find.byType(TextField), typed);
        await tester.pump();
        expect(find.textContaining('aranıyor'), findsNothing, reason: typed);
        expect(find.text('Sonuç yok'), findsNothing, reason: typed);
      }
      await tester.pump(AddHoldingViewModel.searchDelay);
      expect(find.text('SAHOL aranıyor…'), findsOneWidget);
      expect(catalog.lookups, ['SAHOL']);
      tester.takeAnnouncements();

      catalog.stockGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('aranıyor'), findsNothing);
      // The status line just goes, so the find is spoken.
      expect(tester.takeAnnouncements().map((a) => a.message), ['SAHOL bulundu']);
    });

    testWidgets('a loaded fund list announces how many funds match', (tester) async {
      final catalog = _FakeCatalog(fundList: funds)..fundsGate = Completer();
      await pumpSearch(tester, 'Yatırım fonu', catalog);
      await search(tester, 'kuveyt');
      tester.takeAnnouncements();
      catalog.fundsGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(tester.takeAnnouncements().map((a) => a.message), ['1 fon bulundu']);
    });

    testWidgets('a company name with Turkish letters is not checked as a ticker', (tester) async {
      final catalog = _FakeCatalog(closes: {'GBRE': sahol, 'TRK': sahol, 'DOU': sahol});
      await pumpSearch(tester, 'Hisse senedi', catalog);
      for (final typed in ['Gübre', 'Türk', 'Doğuş', 'ŞEKER', 'koç a']) {
        await search(tester, typed);
        expect(find.textContaining('Bulunamadı'), findsNothing, reason: typed);
        expect(find.textContaining('aranıyor'), findsNothing, reason: typed);
      }
      expect(catalog.lookups, isEmpty);
      expect(find.text('Sonuç yok'), findsOneWidget);
    });

    testWidgets('a prefix of a popular ticker is not checked', (tester) async {
      final catalog = _FakeCatalog();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      for (final typed in ['ASE', 'ASEL', 'thy']) {
        await search(tester, typed);
      }
      expect(catalog.lookups, isEmpty);
      expect(find.text('THYAO'), findsOneWidget);
    });

    testWidgets('after a failed fund list, typing waits for a pause to retry', (tester) async {
      final catalog = _FakeCatalog(fundList: funds)..fundsFail = true;
      await pumpSearch(tester, 'Yatırım fonu', catalog);
      await search(tester, 'k');
      // The first load fails; the pause after the first keystroke retries once.
      expect(catalog.fundLoads, 2);
      const failed = 'Fon listesi alınamadı. Popüler fonlar arasında arandı.';
      expect(find.text(failed), findsOneWidget);

      for (final typed in ['ku', 'kuv', 'kuve']) {
        await tester.enterText(find.byType(TextField), typed);
        await tester.pump();
        expect(find.text(failed), findsOneWidget, reason: typed);
        expect(find.text('Fon listesi yükleniyor…'), findsNothing, reason: typed);
      }
      expect(catalog.fundLoads, 2);

      // A retry keeps the failure line until it succeeds.
      catalog
        ..fundsFail = false
        ..fundsGate = Completer();
      await tester.pump(AddHoldingViewModel.searchDelay);
      expect(catalog.fundLoads, 3);
      expect(find.text(failed), findsOneWidget);
      catalog.fundsGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text(failed), findsNothing);
      expect(find.text('KLU'), findsOneWidget);
    });

    testWidgets('leaving S4 while a ticker check runs is safe', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol})..stockGate = Completer();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      await search(tester, 'SAHOL');
      expect(catalog.lookups, ['SAHOL']);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.text('Ana sayfa'), findsOneWidget);
      catalog.stockGate!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaving S4 while the fund list loads is safe', (tester) async {
      final catalog = _FakeCatalog(fundList: funds)..fundsGate = Completer();
      await pumpSearch(tester, 'Yatırım fonu', catalog);
      await search(tester, 'kuveyt');
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      catalog.fundsGate!.complete();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a check that ends after switching to crypto shows nothing', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol})..stockGate = Completer();
      await _pumpS4(tester, catalog: catalog);
      await tester.tap(find.text('Hisse senedi'));
      await tester.pump();
      await search(tester, 'SAHOL');
      await tester.tap(find.bySemanticsLabel('Geri'));
      await tester.pump();
      await tester.tap(find.text('Kripto'));
      await tester.pump();
      catalog.stockGate!.complete();
      await tester.pump();
      expect(find.textContaining('aranıyor'), findsNothing);
      expect(find.text('SAHOL'), findsNothing);
      expect(find.text('Bitcoin'), findsOneWidget);

      // Back on stocks the old answer is gone too.
      await tester.tap(find.bySemanticsLabel('Geri'));
      await tester.pump();
      await tester.tap(find.text('Hisse senedi'));
      await tester.pump();
      expect(find.text('SAHOL'), findsNothing);
    });

    testWidgets('a found ticker keeps its price through a price refresh', (tester) async {
      final catalog = _FakeCatalog(closes: {'SAHOL': sahol})..stockGate = Completer();
      await pumpSearch(tester, 'Hisse senedi', catalog);
      await search(tester, 'sahol');
      // A refresh starts before the check ends and finishes after it.
      final portfolio = tester.element(find.byType(AddHoldingScreen)).read<PortfolioViewModel>();
      final refreshed = portfolio.refreshPrices();
      catalog.stockGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text(tr.price(95.4)), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await refreshed;
      await tester.pump();
      expect(find.text('SAHOL'), findsOneWidget);
      expect(find.text(tr.price(95.4)), findsOneWidget);

      // And through a refresh that starts after it.
      unawaited(portfolio.refreshPrices());
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text(tr.price(95.4)), findsOneWidget);
    });

    testWidgets('search results render in the dark theme', (tester) async {
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpS4(tester, brightness: Brightness.dark, catalog: _FakeCatalog());
      await tester.tap(find.text('Hisse senedi'));
      await tester.pump();
      await search(tester, 'xyzqw');
      final line = tester.widget<Text>(find.text('Bulunamadı: XYZQW'));
      expect(line.style!.color, BirikimColors.dark.inkMuted);
    });
  });
}
