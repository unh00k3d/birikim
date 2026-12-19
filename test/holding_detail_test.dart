// S3 holding detail against the design screens (05/06-S3-detail-*.png).
import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/day.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/holding_detail/holding_detail_screen.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/holding_detail_harness.dart';

void main() {
  for (final brightness in Brightness.values) {
    group('S3 header and stats (${brightness.name})', () {
      testWidgets('çeyrek matches the design', (tester) async {
        await pumpHoldingDetail(tester, 'h1', brightness: brightness);
        expect(find.text('Altın ve madenler'), findsOneWidget);
        expect(find.text('₺'), findsOneWidget);
        expect(find.text('Çeyrek altın'), findsOneWidget);
        expect(find.text('6 adet elde'), findsOneWidget);
        expect(find.text('62.880,00 ₺'), findsOneWidget);
        expect(find.text('Gerçekleşmemiş +22.120,00 ₺ (+54,3 %)'), findsOneWidget);

        expect(find.text('10.480,00 ₺'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^Bugün \d\d:\d\d$')), findsOneWidget);
        expect(find.text('6.793,33 ₺'), findsOneWidget);
        expect(find.text('40.760,00 ₺'), findsOneWidget);
        expect(find.text('Eldeki miktarın maliyeti'), findsOneWidget);
        expect(find.text('+22.120,00 ₺'), findsOneWidget);
        expect(find.text('+54,3 %'), findsOneWidget);
        expect(find.text('Satış yok'), findsOneWidget);
        expect(find.text('+10.330,86 ₺'), findsOneWidget);
        expect(find.text('TÜFE Eylül 2026 ile'), findsOneWidget);
        expect(find.text('Alış ekle'), findsOneWidget);
        expect(find.text('Satış ekle'), findsOneWidget);
      });

      testWidgets('USD shows realised gain and a real loss', (tester) async {
        await pumpHoldingDetail(tester, 'h3', brightness: brightness);
        expect(find.text('Döviz'), findsOneWidget);
        expect(find.text('4.500 USD elde'), findsOneWidget);
        expect(find.text('210.825,00 ₺'), findsOneWidget);
        expect(find.text('+4.730,00 ₺'), findsOneWidget);
        expect(find.text('Geçmiş satışlardan'), findsOneWidget);
        expect(find.text('−38.521,39 ₺'), findsOneWidget);
      });
    });
  }

  testWidgets('gains follow the display unit, prices stay in lira', (tester) async {
    await pumpHoldingDetail(tester, 'h1', unit: DisplayUnit.gramGold);
    expect(find.text('gr altın'), findsOneWidget);
    // 62.880 / 6.410 per gram.
    expect(find.text('9,81 gr'), findsOneWidget);
    expect(find.text('10.480,00 ₺'), findsOneWidget);
  });

  testWidgets('a sold-out holding says the position is closed', (tester) async {
    await pumpHoldingDetail(
      tester,
      'h1',
      transactions: [
        PortfolioTransaction(
          id: 'a',
          holdingId: 'h1',
          date: DateTime.utc(2025, 3, 12),
          side: TxSide.buy,
          quantity: 2,
          price: 5000,
        ),
        PortfolioTransaction(
          id: 'b',
          holdingId: 'h1',
          date: DateTime.utc(2025, 6, 1),
          side: TxSide.sell,
          quantity: 2,
          price: 6000,
        ),
      ],
    );
    expect(find.text('0 adet elde'), findsOneWidget);
    expect(find.text('Pozisyon kapandı'), findsOneWidget);
    expect(find.text('+2.000,00 ₺'), findsOneWidget);
  });

  testWidgets('a sale at exactly the average cost shows a zero realised gain', (tester) async {
    await pumpHoldingDetail(
      tester,
      'h1',
      transactions: [
        PortfolioTransaction(
          id: 'a',
          holdingId: 'h1',
          date: DateTime.utc(2025, 3, 12),
          side: TxSide.buy,
          quantity: 4,
          price: 5000,
        ),
        PortfolioTransaction(
          id: 'b',
          holdingId: 'h1',
          date: DateTime.utc(2025, 6, 1),
          side: TxSide.sell,
          quantity: 1,
          price: 5000,
        ),
      ],
    );
    expect(find.text('Satış yok'), findsNothing);
    expect(find.text('Geçmiş satışlardan'), findsOneWidget);
    expect(find.text('+0,00 ₺'), findsOneWidget);
  });

  testWidgets('real gain before the TÜFE series reads "Hesaplanamıyor"', (tester) async {
    await pumpHoldingDetail(tester, 'h1', tufe: TufeSeries({'2025-06': 100, '2025-07': 102}));
    expect(find.text('Hesaplanamıyor'), findsOneWidget);
    expect(
      find.text(
        'Enflasyon verisi Haziran 2025 itibarıyla mevcut; daha eski alımlarınız hesaplanamıyor.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('TL cash has no buy/sell bar', (tester) async {
    await pumpHoldingDetail(tester, 'h6');
    expect(find.text('TL nakit'), findsOneWidget);
    expect(find.text('25.000,00 ₺ elde'), findsOneWidget);
    expect(find.text('Alış ekle'), findsNothing);
  });

  testWidgets('"Satış ekle" opens S5 on a sell of this holding', (tester) async {
    final h = await pumpHoldingDetail(tester, 'h3');
    await tester.tap(find.text('Satış ekle'));
    await tester.pumpAndSettle();
    final s = h.pushed.single;
    expect(s.name, Routes.transaction);
    final args = s.arguments! as TransactionFormArgs;
    expect((args.instrumentId, args.holdingId, args.side), ('USD', 'h3', TxSide.sell));
  });

  group('S3 transactions', () {
    testWidgets('lists them newest first with chip, meta and total', (tester) async {
      await pumpHoldingDetail(tester, 'h3');
      await scrollDetailTo(tester, find.text('3.000 USD × 32,30 ₺'));
      expect(find.text('İşlemler'), findsOneWidget);
      expect(find.text('Düzenlemek için dokunun'), findsOneWidget);
      final titles = [
        '500 USD × 45,20 ₺',
        '2.000 USD × 40,90 ₺',
        '3.000 USD × 32,30 ₺',
      ].map((t) => tester.getTopLeft(find.text(t)).dy).toList();
      expect(titles, orderedEquals([...titles]..sort()));
      expect(find.text('Satış'), findsOneWidget);
      expect(find.text('Alış'), findsNWidgets(2));
      expect(find.text('14.05.2026 · Tatil'), findsOneWidget);
      expect(find.text('22.600,00 ₺'), findsOneWidget);
      expect(find.text('96.900,00 ₺'), findsOneWidget);
    });

    testWidgets('a fee shows in the meta and the total', (tester) async {
      await pumpHoldingDetail(tester, 'h4');
      await scrollDetailTo(tester, find.text('20.01.2025 · Komisyon 150,00 ₺ · Borsa'));
      // 0,015 × 3.600.000 + 150.
      // Same as "Toplam yatırılan" here: one buy, nothing sold.
      expect(find.text('54.150,00 ₺'), findsNWidgets(2));
    });

    testWidgets('TL cash rows read "Giriş" with the amount only', (tester) async {
      await pumpHoldingDetail(tester, 'h6');
      expect(find.text('Giriş'), findsOneWidget);
      expect(find.text('Alış'), findsNothing);
      expect(find.text('01.07.2026 · Kenarda'), findsOneWidget);
      expect(find.textContaining('×'), findsNothing);
    });

    testWidgets('a pending row says it waits for sync', (tester) async {
      await pumpHoldingDetail(
        tester,
        'h1',
        transactions: [
          PortfolioTransaction(
            id: 'p',
            holdingId: 'h1',
            date: DateTime.utc(2026, 1, 5),
            side: TxSide.buy,
            quantity: 1,
            price: 9000,
            pendingSync: true,
          ),
        ],
      );
      await scrollDetailTo(tester, find.text('Senkronizasyon bekliyor'));
      expect(find.text('Senkronizasyon bekliyor'), findsOneWidget);
    });

    testWidgets('the pending mark fades out once the change has synced', (tester) async {
      final pending = PortfolioTransaction(
        id: 'p',
        holdingId: 'h1',
        date: DateTime.utc(2026, 1, 5),
        side: TxSide.buy,
        quantity: 1,
        price: 9000,
        pendingSync: true,
      );
      final h = await pumpHoldingDetail(tester, 'h1', transactions: [pending]);
      await scrollDetailTo(tester, find.text('Senkronizasyon bekliyor'));
      double alpha() => tester.widget<Text>(find.text('Senkronizasyon bekliyor')).style!.color!.a;
      final full = alpha();

      await h.repository.updateTransaction(
        'local',
        PortfolioTransaction(
          id: 'p',
          holdingId: 'h1',
          date: pending.date,
          side: pending.side,
          quantity: pending.quantity,
          price: pending.price,
        ),
      );
      await tester.pump(); // the stream delivers the synced row
      await tester.pump(); // the fade's first frame
      await tester.pump(BirikimMotion.pendingFade ~/ 2);
      expect(alpha(), inExclusiveRange(0, full));
      await tester.pump(BirikimMotion.pendingFade ~/ 2);
      await tester.pump();
      expect(find.text('Senkronizasyon bekliyor'), findsNothing);
    });

    testWidgets('a holding without transactions has no list', (tester) async {
      await pumpHoldingDetail(tester, 'h1', transactions: const []);
      expect(find.text('İşlemler'), findsNothing);
    });

    testWidgets('tapping a row opens S5 to edit it', (tester) async {
      final h = await pumpHoldingDetail(tester, 'h1');
      await scrollDetailTo(tester, find.text('4 adet × 5.650,00 ₺'));
      await tester.tap(find.text('4 adet × 5.650,00 ₺'));
      await tester.pumpAndSettle();
      final s = h.pushed.single;
      expect(s.name, Routes.transaction);
      final args = s.arguments! as TransactionFormArgs;
      expect(args.editing!.id, 't1');
      expect((args.instrumentId, args.holdingId), ('ceyrek', 'h1'));
    });

    Color? flashOf(WidgetTester tester, String title) {
      final boxes = find.ancestor(of: find.text(title), matching: find.byType(ColoredBox));
      for (final e in boxes.evaluate()) {
        final c = (e.widget as ColoredBox).color;
        if (c.a > 0 && c.a < 0.5) return c; // the translucent gold tint
      }
      return null;
    }

    testWidgets('the row just saved in S5 flashes gold, then fades', (tester) async {
      await pumpHoldingDetail(
        tester,
        'h1',
        routeArgs: const HoldingDetailArgs('h1', flashTransactionId: 't2'),
      );
      // pumpAndSettle ran the flash to its end; open S3 again and stop early.
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed(
        Routes.holding,
        arguments: const HoldingDetailArgs('h1', flashTransactionId: 't2'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(flashOf(tester, '2 adet × 9.080,00 ₺'), isNotNull);
      expect(flashOf(tester, '4 adet × 5.650,00 ₺'), isNull);
      await tester.pumpAndSettle();
      expect(flashOf(tester, '2 adet × 9.080,00 ₺'), isNull);
    });
  });

  group('S3 deposit', () {
    // Today is not the design's 21.10.2026, so the deposit is placed 67 days
    // into its 92-day term, as on that day.
    final running = DepositHolding(
      id: 'h5',
      bank: 'Akbank',
      principal: 150000,
      ratePct: 42,
      startDate: dayOnly(DateTime.now()).subtract(const Duration(days: 67)),
      termDays: 92,
    );
    final holdings = [running];

    testWidgets('before maturity matches the design', (tester) async {
      await pumpHoldingDetail(tester, 'h5', holdings: holdings);
      expect(find.text('Vadeli mevduat'), findsOneWidget);
      expect(find.text('Akbank vadeli mevduat'), findsOneWidget);
      expect(find.text('Anapara 150.000,00 ₺ · %42,0 brüt'), findsOneWidget);
      expect(find.text('161.564,38 ₺'), findsNWidgets(2)); // header and "Güncel değer"
      expect(find.text('Birikmiş faiz +11.564,38 ₺ (+7,7 %)'), findsOneWidget);
      expect(find.text('Vadeye ilerleme'), findsOneWidget);
      expect(find.text('25 gün kaldı'), findsOneWidget);
      expect(find.text(f.date(running.startDate)), findsNWidgets(2)); // bar and "Başlangıç"
      expect(find.text(f.date(running.maturityDate)), findsNWidgets(2));

      expect(find.text('150.000,00 ₺'), findsOneWidget);
      expect(find.text('%42,0 brüt'), findsOneWidget);
      expect(find.text('92 gün'), findsOneWidget);
      expect(find.text('11.564,38 ₺'), findsOneWidget);
      expect(find.text('165.879,45 ₺'), findsOneWidget);
      expect(find.text('Reel getiri'), findsOneWidget);
      expect(find.text('Brüt faiz, stopaj hariç'), findsOneWidget);
      expect(find.text('Mevduat koşullarını düzenle'), findsOneWidget);
      expect(find.text('Alış ekle'), findsNothing);
      expect(find.text('İşlemler'), findsNothing);
    });

    testWidgets('after maturity says so in red and stops accruing', (tester) async {
      await pumpHoldingDetail(tester, 'h5'); // sample deposit, matured 15.11.2026
      final done = tester.widget<Text>(find.text('Vadesi doldu'));
      expect(done.style!.color, BirikimColors.light.negative);
      expect(find.text('Birikmiş faiz +15.879,45 ₺ (+10,6 %)'), findsOneWidget);
      expect(find.text('165.879,45 ₺'), findsNWidgets(3));
    });

    testWidgets('edit opens the deposit form on this deposit', (tester) async {
      final h = await pumpHoldingDetail(tester, 'h5', holdings: holdings);
      await tester.tap(find.text('Mevduat koşullarını düzenle'));
      await tester.pumpAndSettle();
      expect(h.pushed.single.name, Routes.depositForm);
      expect(h.pushed.single.arguments, same(running));
    });
  });

  group('S3 delete holding', () {
    Future<void> openSheet(WidgetTester tester) async {
      await scrollDetailTo(tester, find.text('Varlığı sil'));
      await tester.tap(find.text('Varlığı sil'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks first, then deletes and returns to the dashboard', (tester) async {
      final h = await pumpHoldingDetail(tester, 'h1');
      await openSheet(tester);
      expect(find.text('Varlık silinsin mi?'), findsOneWidget);
      expect(
        find.text('“Çeyrek altın” ve ona ait 2 işlemin tamamı silinir. Bu işlem geri alınamaz.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(h.repository.deletedHoldings, isEmpty);
      expect(find.text('Çeyrek altın'), findsOneWidget);

      await openSheet(tester);
      await tester.tap(find.text('Varlığı sil').last);
      await tester.pumpAndSettle();
      expect(h.repository.deletedHoldings, ['h1']);
      expect(find.text('Ana sayfa'), findsOneWidget);
      expect(find.text('Varlık silindi.'), findsOneWidget);
      expect(h.portfolio.holdingById('h1'), isNull);
      expect(h.portfolio.transactionsOf('h1'), isEmpty);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });

    testWidgets('a deposit has its own line', (tester) async {
      await pumpHoldingDetail(tester, 'h5');
      await openSheet(tester);
      expect(find.text('Bu mevduat portföyünüzden kaldırılır.'), findsOneWidget);
    });

    testWidgets('a holding without transactions skips the count', (tester) async {
      await pumpHoldingDetail(tester, 'h1', transactions: const []);
      await openSheet(tester);
      expect(
        find.text('“Çeyrek altın” portföyünüzden kaldırılır. Bu işlem geri alınamaz.'),
        findsOneWidget,
      );
    });
  });
}
