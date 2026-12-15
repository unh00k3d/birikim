// Every screen and state lays out without overflow on a small phone
// (320 × 568 dp) and on a 360 × 740 dp phone with text at 130 %, 145 % and 200 %
// (Android font size / accessibility.md), measured with the app's real
// fonts. Each screen is scrolled from top to bottom, so rows a lazy list
// builds late are checked too. Besides overflow, no word may break in the
// middle ("Te/ma") and no text may be cut off with an ellipsis, except the
// top bar titles that the screen's own heading repeats.
import 'dart:async';
import 'dart:math' as math;

import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/repositories/settings_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/ui/holding_detail/price_history_card.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/settings/settings_screen.dart';
import 'package:birikim/ui/shared/birikim_top_bar.dart';
import 'package:birikim/ui/shared/confirm_sheet.dart';
import 'package:birikim/ui/shared/preferences_view_model.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/add_holding_harness.dart';
import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';
import 'support/real_fonts.dart';
import 'support/transaction_form_harness.dart';
import 'support/settings_harness.dart';

/// A phone to lay the screens out on.
typedef _Phone = ({String name, Size size, double scale});

const _phones = <_Phone>[
  (name: 'small phone (320 × 568)', size: Size(320, 568), scale: 1.0),
  (name: '360 × 740 at 1.3x text', size: Size(360, 740), scale: 1.3),
  // The largest text that still keeps side-by-side layouts (largeTextScale
  // stacks them from 1.5x), as the phone's biggest font size does.
  (name: '360 × 740 at 1.45x text', size: Size(360, 740), scale: 1.45),
  (name: '360 × 740 at 2.0x text', size: Size(360, 740), scale: 2.0),
];

/// Lays the next pump out on [phone].
void _use(WidgetTester tester, _Phone phone) {
  tester.view
    ..physicalSize = phone.size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = phone.scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Text that belongs on one line: a word, a figure or a share with its
/// "%" ("23,8 %"). A line may break around spaces, "/", "-" and the like,
/// but not inside one of these.
final _word = RegExp(r'[\p{L}\p{N}]+(?:[.,]\p{N}+)*(?: %)?', unicode: true);

/// Fails when text on screen is drawn unreadably: a word split over two
/// lines, or text cut off at its line limit.
void _expectReadable(WidgetTester tester, String? state) {
  final topBars = find.descendant(of: find.byType(BirikimTopBar), matching: find.byType(RichText));
  final exempt = topBars.evaluate().map((e) => e.renderObject).toSet();
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    if (!p.hasSize || exempt.contains(p)) continue;
    final text = p.text.toPlainText(includeSemanticsLabels: false);
    expect(p.didExceedMaxLines, isFalse, reason: '$state: "$text" is cut off');
    for (final m in _word.allMatches(text)) {
      final tops = p
          .getBoxesForSelection(TextSelection(baseOffset: m.start, extentOffset: m.end))
          .map((b) => b.top.round())
          .toSet();
      expect(tops.length, lessThanOrEqualTo(1), reason: '$state: "${m[0]}" breaks in "$text"');
    }
  }
}

/// Fails on any exception so far (a RenderFlex overflow is one) or
/// unreadable text, then scrolls every vertical list on screen from top to
/// bottom, checking again after each step, and back to the top.
Future<void> _expectLaysOut(WidgetTester tester, [String? state]) async {
  expect(tester.takeException(), isNull, reason: state);
  _expectReadable(tester, state);
  final lists = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where((s) => s.position.axis == Axis.vertical && s.position.maxScrollExtent > 0)
      .toList();
  for (final list in lists) {
    final p = list.position;
    while (p.pixels < p.maxScrollExtent) {
      p.jumpTo(math.min(p.pixels + p.viewportDimension * 0.8, p.maxScrollExtent));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$state at ${p.pixels}');
      _expectReadable(tester, '$state at ${p.pixels}');
    }
    p.jumpTo(0);
    await tester.pump();
  }
}

// Long TEFAS names, as the fund list has them.
const _longFund =
    'Ziraat Portföy S&P/OIC COMCEC (İSEDAK) 50 Shariah Şirketleri Katılım Hisse Senedi Fonu';
final _tte = popularFunds.firstWhere((i) => i.sourceKey == 'TTE');

/// The sample portfolio plus a fund with a long name, a popular fund and a
/// stock.
final _holdings = [
  ...sampleHoldings,
  const MarketHolding(id: 'hz', instrumentId: 'fund:ZPC', title: _longFund),
  MarketHolding(id: 'ht', instrumentId: _tte.id, title: _tte.title),
  const MarketHolding(id: 'hs', instrumentId: 'stock:ASELS'),
];
final _transactions = [
  ...sampleTransactions,
  for (final (id, h, qty, price) in [
    ('tz', 'hz', 125000.0, 1.284512),
    ('tt', 'ht', 4200.0, 2.6),
    ('ts', 'hs', 35.0, 298.4),
  ])
    PortfolioTransaction(
      id: id,
      holdingId: h,
      date: DateTime.utc(2026, 9, 2),
      side: TxSide.buy,
      quantity: qty,
      price: price,
    ),
];

/// A stored daily price for every held instrument since 2024, so S3 shows
/// its price chart.
Map<String, Map<String, double>> _histories() {
  final today = DateTime.now();
  return {
    for (final e in _prices().prices.entries)
      e.key: {
        for (var d = DateTime.utc(2024); d.isBefore(today); d = d.add(const Duration(days: 1)))
          isoDay(d): e.value * (0.6 + 0.4 * d.difference(DateTime.utc(2024)).inDays / 1100),
      },
  };
}

PriceSnapshot _prices({Set<String> failed = const {}}) => PriceSnapshot(
  prices: {...SamplePriceRepository.prices, 'fund:ZPC': 1.402215},
  asOf: DateTime.now(),
  failed: failed,
  lastKnownAt: {for (final id in failed) id: DateTime(2026, 10, 20, 18, 40)},
  priceDays: {
    'fund:ZPC': DateTime.utc(2026, 11, 20),
    _tte.id: DateTime.utc(2026, 11, 20),
    'stock:ASELS': DateTime.utc(2026, 11, 20),
  },
);

final _fundList = [
  for (final i in popularFunds) FundInfo(code: i.sourceKey!, title: i.title!),
  const FundInfo(code: 'ZPC', title: _longFund),
  const FundInfo(
    code: 'KPC',
    title: 'Kuveyt Türk Portföy Kısa Vadeli Kira Sertifikaları Katılım (TL) Fonu',
  ),
];

/// Scrolls the screen's list until [finder] is on screen and taps it.
Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty ||
      !tester.getRect(finder).overlaps(Offset.zero & tester.view.physicalSize)) {
    await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  for (final phone in _phones) {
    group(phone.name, () {
      testWidgets('S2 dashboard, with a failed price and long fund names', (tester) async {
        _use(tester, phone);
        await pumpDashboard(
          tester,
          holdings: _holdings,
          transactions: _transactions,
          prices: _prices(failed: {'BTC'}),
        );
        await _expectLaysOut(tester);
      });

      testWidgets('S2 empty state', (tester) async {
        _use(tester, phone);
        await pumpDashboard(tester, holdings: const [], transactions: const []);
        await _expectLaysOut(tester);
      });

      for (final id in ['h1', 'h3', 'h4', 'h5', 'h6', 'hz', 'ht', 'hs']) {
        testWidgets('S3 $id, then its delete sheet', (tester) async {
          _use(tester, phone);
          await pumpHoldingDetail(
            tester,
            id,
            holdings: _holdings,
            transactions: _transactions,
            prices: _prices(failed: {'BTC'}),
            histories: _histories(),
            size: phone.size,
          );
          await _expectLaysOut(tester);
          // The price chart was among what was checked.
          if (id != 'h5' && id != 'h6') {
            await scrollDetailTo(tester, find.byType(PriceHistoryCard));
            await _expectLaysOut(tester, 'price chart');
          }
          if (id == 'h6') return; // TL cash can't be deleted
          await _tapScrolled(tester, find.text('Varlığı sil'));
          await _expectLaysOut(tester, 'delete sheet');
        });
      }

      testWidgets('S4 step 1 and every market list', (tester) async {
        _use(tester, phone);
        await pumpAddHolding(tester, catalog: FakeListedCatalog(fundList: _fundList));
        await _expectLaysOut(tester, 'step 1');
        for (final type in [
          'Altın ve madenler',
          'Döviz',
          'Yatırım fonu',
          'Hisse senedi',
          'Kripto',
        ]) {
          await _tapScrolled(tester, find.text(type));
          await _expectLaysOut(tester, type);
          await tester.tap(find.text('←'));
          await tester.pumpAndSettle();
        }
      });

      testWidgets('S4 fund search: results, loading, failed, no match', (tester) async {
        _use(tester, phone);
        final catalog = FakeListedCatalog(fundList: _fundList);
        await pumpAddHolding(tester, catalog: catalog);
        await _tapScrolled(tester, find.text('Yatırım fonu'));
        await searchS4(tester, 'portföy');
        await _expectLaysOut(tester, 'results');
        await searchS4(tester, 'qqqq');
        await _expectLaysOut(tester, 'no match');

        // A fresh S4 that has not loaded the list yet.
        final slow = FakeListedCatalog(fundList: _fundList)..fundsGate = Completer();
        await pumpAddHolding(tester, catalog: slow);
        await _tapScrolled(tester, find.text('Yatırım fonu'));
        await searchS4(tester, 'katılım');
        expect(find.text('Fon listesi yükleniyor…'), findsOneWidget);
        await _expectLaysOut(tester, 'loading');
        slow
          ..fundsFail = true
          ..fundsGate!.complete();
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('Fon listesi alınamadı'), findsOneWidget);
        await _expectLaysOut(tester, 'failed');
      });

      testWidgets('S4 stock lookup: checking, found, not found, failed', (tester) async {
        _use(tester, phone);
        final catalog = FakeListedCatalog(
          closes: {'SAHOL': ListedPrice(95.4, DateTime.utc(2026, 11, 20))},
        )..stockGate = Completer();
        await pumpAddHolding(tester, catalog: catalog);
        await _tapScrolled(tester, find.text('Hisse senedi'));
        await searchS4(tester, 'sahol');
        expect(find.text('SAHOL aranıyor…'), findsOneWidget);
        await _expectLaysOut(tester, 'checking');
        catalog.stockGate!.complete();
        await tester.pump();
        await tester.pump();
        expect(find.text('SAHOL'), findsOneWidget);
        await _expectLaysOut(tester, 'found');
        await searchS4(tester, 'xyzqw');
        expect(find.text('Bulunamadı: XYZQW'), findsOneWidget);
        await _expectLaysOut(tester, 'not found');
        catalog.stocksFail = true;
        await searchS4(tester, 'pgsus');
        expect(find.text('Hisse kontrol edilemedi. Bağlantınızı kontrol edin.'), findsOneWidget);
        await _expectLaysOut(tester, 'failed');
      });

      testWidgets('deposit form with the custom term and an error', (tester) async {
        _use(tester, phone);
        await pumpAddHolding(tester, route: Routes.depositForm);
        final fields = find.byType(TextField);
        await tester.enterText(fields.at(0), 'Ziraat Bankası Kadıköy Şubesi');
        await tester.enterText(fields.at(1), '1.250.000,00');
        await tester.enterText(fields.at(2), '42,5');
        await _tapScrolled(tester, find.text('Özel'));
        await _expectLaysOut(tester, 'custom term');
        await tester.tap(find.text('Mevduatı kaydet'));
        await tester.pumpAndSettle();
        expect(find.text('Vade gün sayısını girin.'), findsOneWidget);
        await _expectLaysOut(tester, 'error');
      });

      for (final (name, args) in [
        ('buy', const TransactionFormArgs(instrumentId: 'ceyrek', holdingId: 'h1')),
        ('crypto', const TransactionFormArgs(instrumentId: 'BTC', holdingId: 'h4')),
        ('cash', const TransactionFormArgs(instrumentId: 'TRY', holdingId: 'h6')),
        (
          'long fund name',
          const TransactionFormArgs(instrumentId: 'fund:ZPC', holdingId: 'hz', title: _longFund),
        ),
        ('stock', const TransactionFormArgs(instrumentId: 'stock:ASELS', holdingId: 'hs')),
      ]) {
        testWidgets('S5 $name', (tester) async {
          _use(tester, phone);
          await pumpTransactionForm(
            tester,
            args,
            holdings: _holdings,
            transactions: _transactions,
            size: phone.size,
            priceDays: {'fund:ZPC': DateTime.utc(2026, 11, 20)},
          );
          await _expectLaysOut(tester);
        });
      }

      testWidgets('S5 sell with the oversell error box', (tester) async {
        _use(tester, phone);
        await pumpTransactionForm(
          tester,
          const TransactionFormArgs(instrumentId: 'USD', holdingId: 'h3', side: TxSide.sell),
          size: phone.size,
        );
        await enterField(tester, 'Miktar (USD)', '999999');
        await tapSave(tester);
        expect(find.textContaining('fazla'), findsWidgets);
        await _expectLaysOut(tester, 'error box');
      });

      testWidgets('S5 edit, then its delete sheet', (tester) async {
        _use(tester, phone);
        await pumpTransactionForm(
          tester,
          TransactionFormArgs.edit(sampleTransactions.first, instrumentId: 'ceyrek'),
          size: phone.size,
        );
        await _expectLaysOut(tester);
        await _tapScrolled(tester, find.text('İşlemi sil'));
        await _expectLaysOut(tester, 'delete sheet');
      });

      testWidgets('S6 settings', (tester) async {
        _use(tester, phone);
        SharedPreferences.setMockInitialValues({});
        final settings = SettingsRepository(await SharedPreferences.getInstance());
        await tester.pumpWidget(
          ChangeNotifierProvider(
            create: (_) => PreferencesViewModel(settings),
            child: withSettingsDeps(
              MaterialApp(theme: birikimTheme(Brightness.light), home: const SettingsScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _expectLaysOut(tester);
      });

      testWidgets('typed confirm sheet with the keyboard up', (tester) async {
        _use(tester, phone);
        tester.view.viewInsets = FakeViewPadding(bottom: phone.size.height * 0.4);
        addTearDown(tester.view.resetViewInsets);
        await tester.pumpWidget(
          MaterialApp(
            theme: birikimTheme(Brightness.light),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showConfirmSheet(
                  context,
                  title: 'Hesap ve tüm veriler silinsin mi?',
                  body:
                      'Tüm varlıklarınız, işlemleriniz ve ayarlarınız kalıcı olarak silinir. '
                      'Bu işlem geri alınamaz.',
                  confirmLabel: 'Hesabı sil',
                  confirmWord: 'SİL',
                ),
                child: const Text('aç'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('aç'));
        await tester.pumpAndSettle();
        await _expectLaysOut(tester);
        // The action can be reached by scrolling.
        await tester.scrollUntilVisible(
          find.text('Hesabı sil'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }
}
