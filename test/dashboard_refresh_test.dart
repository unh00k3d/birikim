// Refreshing prices from S2 (US-2.4, US-2.5): the ↻ spins and the figures
// pulse while the old values stay on screen, then the total counts to the
// new value and a toast confirms; the chip follows every price state.
import 'dart:async';

import 'package:birikim/core/format/tr_format.dart' as f;
import 'package:birikim/data/repositories/price_repository.dart';
import 'package:birikim/domain/models/price_snapshot.dart';
import 'package:birikim/ui/dashboard/total_hero.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

const refreshingLabel = 'Fiyatlar güncelleniyor… son değerler gösteriliyor';

/// Hero total as shown, e.g. "633.669,38 ₺".
String heroText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: find.byType(TotalHero), matching: find.byType(Text)))
    .skip(1) // "Toplam birikim"
    .map((t) => t.data)
    .join();

double heroOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.descendant(of: find.byType(TotalHero), matching: find.byType(FadeTransition)).first,
    )
    .opacity
    .value;

double glyphTurns(WidgetTester tester) => tester
    .widget<RotationTransition>(
      find.ancestor(of: find.text('↻'), matching: find.byType(RotationTransition)),
    )
    .turns
    .value;

/// Lets the toast leave, so no timer outlives the test.
Future<void> finishToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('↻ keeps the old values, spins and pulses, then counts to the new total', (
    tester,
  ) async {
    final repo = FakePriceRepository(samplePrices());
    final vm = await pumpDashboard(tester, priceRepository: repo);
    final before = heroText(tester);
    expect(before, '${f.n2(vm.summary!.totalValue)}₺');

    repo.pending = Completer();
    await tester.tap(find.text('↻'));
    await tester.pump();
    expect(find.text(refreshingLabel), findsOneWidget);
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, PriceStatus.refreshing);

    // Half a pulse cycle in: dimmed to 40 %, ↻ mid-turn, values unchanged.
    await tester.pump(const Duration(milliseconds: 550));
    expect(heroOpacity(tester), closeTo(0.4, 0.01));
    expect(glyphTurns(tester), greaterThan(0));
    expect(heroText(tester), before);

    // USD up from 46,85 to 50 ₺: the 4.500 USD holding gains 14.175 ₺.
    final after = '${f.n2(vm.summary!.totalValue + 14175)}₺';
    repo.pending!.complete(
      PriceSnapshot(prices: {...SamplePriceRepository.prices, 'USD': 50.0}, asOf: DateTime.now()),
    );
    await tester.pump();
    expect(find.text('Fiyatlar güncellendi.'), findsOneWidget);
    expect(find.textContaining('· canlı'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 350)); // counting up
    final mid = heroText(tester);
    expect(mid, isNot(before));
    expect(mid, isNot(after));

    await tester.pump(const Duration(milliseconds: 1200));
    expect(heroText(tester), after);
    expect(heroOpacity(tester), 1);
    await finishToast(tester);
  });

  testWidgets('tapping ↻ again while refreshing starts no second fetch', (tester) async {
    final repo = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, priceRepository: repo);
    expect(repo.refreshCount, 1); // on start

    repo.pending = Completer();
    await tester.tap(find.text('↻'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('↻'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.refreshCount, 2);

    repo.pending!.complete(samplePrices());
    await tester.pump();
    expect(find.text('Fiyatlar güncellendi.'), findsOneWidget);
    await finishToast(tester);
  });

  testWidgets('no held price could be fetched: toast says so, values stay', (tester) async {
    final repo = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, priceRepository: repo);
    final before = heroText(tester);
    final at = DateTime(2026, 10, 20, 18, 40);
    repo.snapshot = samplePrices(
      failed: {'ceyrek', 'gram', 'USD', 'BTC'},
      lastKnownAt: {'ceyrek': at, 'gram': at, 'USD': at, 'BTC': at},
    );

    await tester.tap(find.text('↻'));
    await tester.pump();
    expect(find.text('Güncel fiyatlar alınamadı. Son fiyatlar kullanılıyor.'), findsOneWidget);
    expect(find.text('Fiyatlar güncellendi.'), findsNothing);
    expect(find.textContaining('4 varlığın fiyatı alınamadı'), findsOneWidget);
    expect(heroText(tester), before);
    await finishToast(tester);
  });

  testWidgets('offline: chip says so and ↻ does not fetch', (tester) async {
    final repo = FakePriceRepository(
      samplePrices(),
      cached: PriceSnapshot(
        prices: SamplePriceRepository.prices,
        asOf: DateTime(2026, 10, 20, 18, 40),
      ),
    );
    await pumpDashboard(tester, priceRepository: repo, offline: true);
    expect(find.text('Çevrimdışı · kayıtlı veriler · Fiyatlar: 20.10.2026 18:40'), findsOneWidget);
    expect(heroText(tester), endsWith('₺'));

    await tester.tap(find.text('↻'));
    await tester.pump();
    expect(find.text('Çevrimdışısınız — kayıtlı fiyatlar gösteriliyor.'), findsOneWidget);
    expect(repo.refreshCount, 0);
    await finishToast(tester);
  });

  testWidgets('prices older than 24 hours are flagged as stale', (tester) async {
    final at = DateTime.now().subtract(const Duration(hours: 30));
    await pumpDashboard(
      tester,
      prices: PriceSnapshot(prices: SamplePriceRepository.prices, asOf: at),
    );
    expect(tester.widget<StatusChip>(find.byType(StatusChip)).status, PriceStatus.stale);
    expect(find.text('Fiyatlar eski · ${f.dateTime(at)} itibarıyla'), findsOneWidget);
  });

  testWidgets('no spin or pulse when animations are disabled', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final repo = FakePriceRepository(samplePrices());
    await pumpDashboard(tester, priceRepository: repo);

    repo.pending = Completer();
    await tester.tap(find.text('↻'));
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text(refreshingLabel), findsOneWidget);
    expect(heroOpacity(tester), 1);
    expect(glyphTurns(tester), 0);

    repo.pending!.complete(samplePrices());
    await tester.pump();
    await finishToast(tester);
  });
}
