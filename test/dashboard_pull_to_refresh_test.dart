// Pull to refresh on S2 (US-2.5): pulling the dashboard down refreshes the
// prices like ↻, also on the short empty state.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

Future<void> pullDown(WidgetTester tester) async {
  await tester.fling(find.byType(ListView), const Offset(0, 400), 1000);
  await tester.pump(); // start the drag-release animation
  await tester.pump(const Duration(seconds: 1)); // indicator snaps into place
}

void main() {
  testWidgets('pulling the dashboard down refreshes the prices', (tester) async {
    final repo = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, priceRepository: repo);
    expect(repo.refreshCount, 1); // on start

    repo.pending = Completer();
    await pullDown(tester);
    expect(repo.refreshCount, 2);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(find.text('Fiyatlar güncelleniyor… son değerler gösteriliyor'), findsOneWidget);

    repo.pending!.complete(samplePrices());
    await tester.pump();
    expect(find.text('Fiyatlar güncellendi.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.textContaining('· canlı'), findsOneWidget);
  });

  testWidgets('the empty dashboard can be pulled too', (tester) async {
    final repo = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, holdings: const [], transactions: const [], priceRepository: repo);
    await pullDown(tester);
    await tester.pumpAndSettle();
    expect(repo.refreshCount, 2);
    expect(find.text('Fiyatlar güncellendi.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
