import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';
import 'support/holding_detail_harness.dart';

void main() {
  testWidgets('a failed live price shows the red box with the last price time', (tester) async {
    await pumpHoldingDetail(
      tester,
      'h1',
      prices: samplePrices(
        failed: {'ceyrek'},
        lastKnownAt: {'ceyrek': DateTime(2026, 10, 20, 18, 40)},
      ),
    );
    expect(
      find.text('Güncel fiyat alınamadı. 20.10.2026 18:40 tarihli son fiyat kullanılıyor.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed price shows the last known price, its date and the gain from it', (
    tester,
  ) async {
    await pumpHoldingDetail(
      tester,
      'h1',
      prices: samplePrices(
        failed: {'ceyrek'},
        lastKnownAt: {'ceyrek': DateTime(2026, 10, 20, 18, 40)},
      ),
    );
    expect(find.text('20.10.2026 18:40'), findsOneWidget);
    expect(find.textContaining('Bugün'), findsNothing);
    expect(find.text('10.480,00\u00a0₺'), findsWidgets);
    expect(find.text('+22.120,00\u00a0₺'), findsWidgets);
    expect(find.text('Hesaplanamıyor'), findsNothing);
  });

  testWidgets('no box while the price is live', (tester) async {
    await pumpHoldingDetail(tester, 'h1');
    expect(find.textContaining('Güncel fiyat alınamadı'), findsNothing);
  });

  testWidgets('a holding that is gone shows a titled page, a way back and a note', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpHoldingDetail(tester, 'yok');
    expect(find.text('Bu varlık artık portföyünüzde yok.'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Varlık bulunamadı')),
      isSemantics(isHeader: true, namesRoute: true),
    );
    await tester.tap(find.text('←'));
    await tester.pumpAndSettle();
    expect(find.text('Ana sayfa'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('deleting from S3 does not flash the missing-holding note', (tester) async {
    await pumpHoldingDetail(tester, 'h1');
    await scrollDetailTo(tester, find.text('Varlığı sil'));
    await tester.tap(find.text('Varlığı sil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Varlığı sil').last);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.text('Bu varlık artık portföyünüzde yok.'), findsNothing);
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('the last block clears the trade bar, also with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpHoldingDetail(tester, 'h1', size: const Size(411, 900));
    await tester.fling(find.byType(Scrollable).first, const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    final delete = tester.getRect(find.text('Varlığı sil'));
    final bar = tester.getRect(find.text('Alış ekle'));
    expect(delete.bottom, lessThan(bar.top));
  });

  testWidgets('the fade above the trade bar lets taps through to the list', (tester) async {
    await pumpHoldingDetail(tester, 'h1', size: const Size(411, 900));
    final buttonTop = tester.getRect(find.text('Alış ekle')).top;
    // Inside the bar's fade, above its buttons.
    final result = tester.hitTestOnBinding(Offset(200, buttonTop - 20));
    expect(result.path.any((e) => e.target is RenderViewport), isTrue);
  });
}
