// S3 holding detail against the design screens (05/06-S3-detail-*.png).
import 'package:birikim/core/routing/routes.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/tufe_series.dart';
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
        expect(find.text('62.880,00 ₺'), findsOneWidget);
        expect(find.text('Gerçekleşmemiş +22.120,00 ₺ (+54,3 %)'), findsOneWidget);

        expect(find.text('10.480,00 ₺'), findsOneWidget);
        expect(find.textContaining(RegExp(r'^Bugün \d\d:\d\d$')), findsOneWidget);
        expect(find.text('6.793,33 ₺'), findsOneWidget);
        expect(find.text('40.760,00 ₺'), findsOneWidget);
        expect(find.text('Eldeki miktarın maliyeti'), findsOneWidget);
        expect(find.text('+22.120,00 ₺'), findsOneWidget);
        expect(find.text('+54,3 %'), findsOneWidget);
        expect(find.text('Satış yok'), findsOneWidget);
        expect(find.text('+10.330,86 ₺'), findsOneWidget);
        expect(find.text('TÜFE Eylül 2026 ile'), findsOneWidget);
        expect(find.text('Alış ekle'), findsOneWidget);
        expect(find.text('Satış ekle'), findsOneWidget);
      });

      testWidgets('USD shows realised gain and a real loss', (tester) async {
        await pumpHoldingDetail(tester, 'h3', brightness: brightness);
        expect(find.text('Döviz'), findsOneWidget);
        expect(find.text('4.500 USD elde'), findsOneWidget);
        expect(find.text('210.825,00 ₺'), findsOneWidget);
        expect(find.text('+4.730,00 ₺'), findsOneWidget);
        expect(find.text('Geçmiş satışlardan'), findsOneWidget);
        expect(find.text('−38.521,39 ₺'), findsOneWidget);
      });
    });
  }

  testWidgets('gains follow the display unit, prices stay in lira', (tester) async {
    await pumpHoldingDetail(tester, 'h1', unit: DisplayUnit.gramGold);
    expect(find.text('gr altın'), findsOneWidget);
    // 62.880 / 6.410 per gram.
    expect(find.text('9,81 gr'), findsOneWidget);
    expect(find.text('10.480,00 ₺'), findsOneWidget);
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
    expect(find.text('+2.000,00 ₺'), findsOneWidget);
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
}
