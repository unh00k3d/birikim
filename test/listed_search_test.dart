// Fund and stock search behind S4 (TEFAS fund list, the one-day cache) and
// the price-day notes on S5 and S3. No real network calls.
import 'dart:async';
import 'dart:convert';

import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/data/remote/tefas_api.dart';
import 'package:birikim/data/repositories/listed_catalog_repository.dart';
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/domain/models/instrument.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/transaction_form/transaction_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/holding_detail_harness.dart';
import 'support/transaction_form_harness.dart';

/// Counts fund-list fetches; each answers when [gate] completes.
class _FakeTefas extends TefasApi {
  int calls = 0;
  Completer<void>? gate;
  List<FundInfo> list = const [FundInfo(code: 'KLU', title: 'Kuveyt Türk')];

  @override
  Future<List<FundInfo>> fetchFundList() async {
    calls++;
    await gate?.future;
    return list;
  }
}

void main() {
  group('fund names', () {
    test('TEFAS capitals are title-cased with Turkish rules', () {
      expect(
        f.titleCaseTr('AK PORTFÖY YENİ TEKNOLOJİLER YABANCI HİSSE SENEDİ FONU'),
        'Ak Portföy Yeni Teknolojiler Yabancı Hisse Senedi Fonu',
      );
      expect(
        f.titleCaseTr('KUVEYT TÜRK PORTFÖY PARA PİYASASI KATILIM (TL) FONU'),
        'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu',
      );
      expect(f.titleCaseTr('IŞIK PORTFÖY DEĞİŞKEN FON'), 'Işık Portföy Değişken Fon');
    });

    test('abbreviations stay in capitals, "ve" and "ile" in lower case', () {
      expect(
        f.titleCaseTr('İŞ PORTFÖY BIST TEKNOLOJİ GYO VE ENERJİ İLE ALTIN FONU'),
        'İş Portföy BIST Teknoloji GYO ve Enerji ile Altın Fonu',
      );
      expect(f.titleCaseTr('VE PORTFÖY FONU'), 'Ve Portföy Fonu'); // first word
    });

    test('English words use English casing', () {
      expect(
        f.titleCaseTr('MARMARA CAPITAL PORTFÖY HİSSE SENEDİ (TL) FONU'),
        'Marmara Capital Portföy Hisse Senedi (TL) Fonu',
      );
    });

    test('an ASCII I after e, i, ö or ü is read as i (real TEFAS names)', () {
      expect(f.titleCaseTr('BULLS PORTFÖY ATAK DEĞIŞKEN FON'), 'Bulls Portföy Atak Değişken Fon');
      expect(f.titleCaseTr('AK PORTFÖY GÜMÜŞ FON SEPETI FONU'), 'Ak Portföy Gümüş Fon Sepeti Fonu');
      expect(f.titleCaseTr('ORTA VADELI BORÇLANMA'), 'Orta Vadeli Borçlanma');
      // Elsewhere it stays ı, also in a word that has an İ.
      expect(
        f.titleCaseTr('KUVEYT TÜRK PORTFÖY KISA VADELİ KİRA SERTİFİKALARI KATILIM FONU'),
        'Kuveyt Türk Portföy Kısa Vadeli Kira Sertifikaları Katılım Fonu',
      );
      expect(f.titleCaseTr('İŞ PORTFÖY KADIKÖY SINIRLAMALI'), 'İş Portföy Kadıköy Sınırlamalı');
    });

    test('foreign words and brand names use English casing', () {
      expect(
        f.titleCaseTr('RE-PIE  PORTFÖY BİRİNCİ KATILIM SERBEST FON'),
        'Re-Pie  Portföy Birinci Katılım Serbest Fon',
      );
      expect(f.titleCaseTr('TRIVE PORTFÖY ALTIN FONU'), 'Trive Portföy Altın Fonu');
      expect(f.titleCaseTr('TRİVE PORTFÖY HİSSE SENEDİ SERBEST FON'), startsWith('Trive Portföy'));
      expect(
        f.titleCaseTr('İSTANBUL PORTFÖY BLOCKCHAIN TEKNOLOJİLERİ DEĞİŞKEN FON'),
        'İstanbul Portföy Blockchain Teknolojileri Değişken Fon',
      );
      expect(
        f.titleCaseTr('PORTFÖY BLOCKCHAİN VE FINTECH FONU'),
        'Portföy Blockchain ve Fintech Fonu',
      );
      expect(f.titleCaseTr('A1 CAPİTAL PORTFÖY ALTIN FONU'), 'A1 Capital Portföy Altın Fonu');
      // The first letter stays as written.
      expect(f.titleCaseTr('INVEO PORTFÖY INTER SERBEST FON'), 'Inveo Portföy Inter Serbest Fon');
    });

    test('more abbreviations stay in capitals, also around a "/"', () {
      expect(
        f.titleCaseTr('ZİRAAT PORTFÖY S&P/OIC COMCEC (İSEDAK) 50 SHARİAH ŞİRKETLERİ FONU'),
        'Ziraat Portföy S&P/OIC COMCEC (İSEDAK) 50 Shariah Şirketleri Fonu',
      );
      expect(f.titleCaseTr('BV PORTFÖY ALTIN KATILIM FONU'), 'BV Portföy Altın Katılım Fonu');
      expect(
        f.titleCaseTr('GARANTİ PORTFÖY GARANTİ BBVA İKLİM'),
        'Garanti Portföy Garanti BBVA İklim',
      );
      expect(f.titleCaseTr('DENİZ PORTFÖY BİST TEMETTÜ 25'), 'Deniz Portföy BİST Temettü 25');
      expect(f.titleCaseTr('MT PORTFÖY BIST HALKA ARZ'), 'MT Portföy BIST Halka Arz');
      for (final a in ['TTF', 'FMV', 'TED', 'TEV', 'DMR', 'MAB']) {
        expect(f.titleCaseTr('İŞ PORTFÖY $a SERBEST FON'), 'İş Portföy $a Serbest Fon', reason: a);
      }
    });

    test('names that are not all capitals are left alone', () {
      expect(f.titleCaseTr('Örnek Portföy Fonu'), 'Örnek Portföy Fonu');
    });
  });

  group('TEFAS fund list', () {
    test('rows decode to codes and title-cased names, duplicates dropped', () {
      final list = TefasApi.decodeFundList(
        jsonEncode({
          'resultList': [
            {
              'fonKodu': 'AFT',
              'fonUnvan': 'AK PORTFÖY YENİ TEKNOLOJİLER YABANCI HİSSE SENEDİ FONU',
              'fonTurAciklama': 'Hisse Senedi Şemsiye Fonu',
            },
            {'fonKodu': 'AFT', 'fonUnvan': 'AK PORTFÖY TEKRAR'},
            {'fonKodu': ' KLU ', 'fonUnvan': 'KUVEYT TÜRK PORTFÖY PARA PİYASASI KATILIM (TL) FONU'},
            {'fonKodu': '', 'fonUnvan': 'KODSUZ'},
            {'fonUnvan': 'KODSUZ'},
          ],
        }),
      );
      expect(list.map((i) => i.code), ['AFT', 'KLU']);
      expect(list.first.title, 'Ak Portföy Yeni Teknolojiler Yabancı Hisse Senedi Fonu');
      expect(list.first.category, 'Hisse Senedi Şemsiye Fonu');
      expect(list.last.title, 'Kuveyt Türk Portföy Para Piyasası Katılım (TL) Fonu');
    });

    test('an error answer throws instead of an empty list', () {
      expect(
        () => TefasApi.decodeFundList(jsonEncode({'errorCode': 'E1', 'errorMessage': 'Hata'})),
        throwsFormatException,
      );
      expect(TefasApi.decodeFundList(jsonEncode({'resultList': []})), isEmpty);
    });
  });

  group('live catalog', () {
    test('the fund list is fetched once a day', () async {
      final tefas = _FakeTefas();
      var now = DateTime(2026, 11, 22, 9);
      final catalog = LiveListedCatalog(tefas: tefas, now: () => now);
      await catalog.funds();
      now = now.add(const Duration(hours: 23));
      await catalog.funds();
      expect(tefas.calls, 1);
      now = now.add(const Duration(hours: 2));
      await catalog.funds();
      expect(tefas.calls, 2);
    });

    test('searches while the list loads share one request', () async {
      final tefas = _FakeTefas()..gate = Completer();
      final catalog = LiveListedCatalog(tefas: tefas);
      final a = catalog.funds(), b = catalog.funds();
      tefas.gate!.complete();
      expect((await a).single.code, 'KLU');
      expect(await b, same(await a));
      expect(tefas.calls, 1);
    });

    test('a failed load is not cached', () async {
      final tefas = _FailingOnceTefas();
      final catalog = LiveListedCatalog(tefas: tefas);
      await expectLater(catalog.funds(), throwsException);
      expect((await catalog.funds()).single.code, 'KLU');
    });

    test('the sample catalog lists the popular funds and knows sample tickers', () async {
      final catalog = SampleListedCatalog();
      expect((await catalog.funds()).map((i) => i.code), popularFunds.map((i) => i.sourceKey));
      expect((await catalog.stockClose('ASELS'))!.price, 337);
      expect(await catalog.stockClose('XYZQW'), isNull);
    });
  });

  group('S5 price hint', () {
    final day = DateTime.utc(2026, 11, 20);

    testWidgets('a fund shows its last published price and day', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'fund:KLU'),
        priceDays: {'fund:KLU': day},
      );
      expect(
        find.text('Son fiyat (20.11.2026): ${f.price(5.139677, decimals: 6)}.'),
        findsOneWidget,
      );
      expect(find.textContaining('Bugünün piyasa fiyatı'), findsNothing);
      expect(find.textContaining('Kuyumcu'), findsNothing);
      expect(find.text('ör. Banka'), findsOneWidget);
    });

    testWidgets('a stock shows its last close; without a day, no date', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'stock:ASELS'),
        priceDays: {'stock:ASELS': day},
      );
      expect(find.text('Son kapanış (20.11.2026): ${f.price(337)}.'), findsOneWidget);
      expect(find.text('ör. Banka'), findsOneWidget);
    });

    testWidgets('a stock without a known day leaves the date out', (tester) async {
      await pumpTransactionForm(tester, const TransactionFormArgs(instrumentId: 'stock:ASELS'));
      expect(find.text('Son kapanış: ${f.price(337)}.'), findsOneWidget);
    });

    testWidgets('gold keeps the market price and jeweller wording', (tester) async {
      await pumpTransactionForm(tester, const TransactionFormArgs(instrumentId: 'gram'));
      expect(
        find.text(
          'Bugünün piyasa fiyatı: ${f.price(SamplePriceRepository.prices['gram']!)}. '
          'Kuyumcu fiyatınız farklıysa değiştirin.',
        ),
        findsOneWidget,
      );
      expect(find.text('ör. Kuyumcu'), findsOneWidget);
    });

    testWidgets('the fund hint renders in the dark theme', (tester) async {
      await pumpTransactionForm(
        tester,
        const TransactionFormArgs(instrumentId: 'fund:KLU'),
        priceDays: {'fund:KLU': day},
        brightness: Brightness.dark,
      );
      expect(find.textContaining('Son fiyat (20.11.2026)'), findsOneWidget);
    });
  });

  group('S3 price note', () {
    final day = DateTime.utc(2026, 11, 20);
    final holdings = [
      ...sampleHoldings,
      const MarketHolding(id: 'hs', instrumentId: 'stock:ASELS'),
      const MarketHolding(id: 'hf', instrumentId: 'fund:KLU'),
    ];
    final transactions = [
      ...sampleTransactions,
      for (final (id, h) in [('ts', 'hs'), ('tf', 'hf')])
        PortfolioTransaction(
          id: id,
          holdingId: h,
          date: DateTime.utc(2026, 11, 2),
          side: TxSide.buy,
          quantity: 10,
          price: 1,
        ),
    ];
    PriceSnapshot prices({bool withDays = true}) => PriceSnapshot(
      prices: SamplePriceRepository.prices,
      asOf: DateTime.now(),
      priceDays: withDays ? {'stock:ASELS': day, 'fund:KLU': day} : const {},
    );

    testWidgets('a stock is dated by its close', (tester) async {
      await pumpHoldingDetail(
        tester,
        'hs',
        holdings: holdings,
        transactions: transactions,
        prices: prices(),
      );
      expect(find.text('20.11.2026 kapanışı'), findsOneWidget);
      expect(find.textContaining('Bugün '), findsNothing);
    });

    testWidgets('a fund is dated by its price day', (tester) async {
      await pumpHoldingDetail(
        tester,
        'hf',
        holdings: holdings,
        transactions: transactions,
        prices: prices(),
        brightness: Brightness.dark,
      );
      expect(find.text('20.11.2026 fiyatı'), findsOneWidget);
    });

    testWidgets('without a price day the fetch time stays', (tester) async {
      await pumpHoldingDetail(
        tester,
        'hs',
        holdings: holdings,
        transactions: transactions,
        prices: prices(withDays: false),
      );
      expect(find.textContaining('Bugün '), findsOneWidget);
    });

    testWidgets('gold keeps the fetch time', (tester) async {
      await pumpHoldingDetail(tester, 'h1', prices: prices());
      expect(find.textContaining('Bugün '), findsOneWidget);
    });
  });
}

class _FailingOnceTefas extends _FakeTefas {
  @override
  Future<List<FundInfo>> fetchFundList() async {
    if (calls++ == 0) throw Exception('offline');
    return list;
  }
}
