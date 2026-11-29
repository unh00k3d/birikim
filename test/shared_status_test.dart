import 'package:birikim/core/format/tr_format.dart';
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:birikim/ui/shared/count_up_text.dart';
import 'package:birikim/ui/shared/gain_text.dart';
import 'package:birikim/ui/shared/status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: birikimTheme(brightness),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(20), child: child),
  ),
);

Color? _color(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!.color;

final _at = DateTime(2026, 10, 20, 18, 40);

void main() {
  for (final brightness in Brightness.values) {
    final c = brightness == Brightness.dark ? BirikimColors.dark : BirikimColors.light;

    group('StatusChip (${brightness.name})', () {
      Future<void> pump(WidgetTester tester, StatusChip chip) =>
          tester.pumpWidget(_app(chip, brightness: brightness));

      Color chipBg(WidgetTester tester) {
        final box = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer).first);
        return (box.decoration! as BoxDecoration).color!;
      }

      testWidgets('live', (tester) async {
        await pump(tester, StatusChip.live(pricesAt: _at));
        expect(find.text('Fiyatlar: 18:40 · canlı'), findsOneWidget);
        expect(chipBg(tester), c.positiveBg);
      });

      testWidgets('refreshing', (tester) async {
        await pump(tester, const StatusChip.refreshing());
        expect(find.text('Fiyatlar güncelleniyor… son değerler gösteriliyor'), findsOneWidget);
        expect(chipBg(tester), c.goldTint);
      });

      testWidgets('offline', (tester) async {
        await pump(tester, StatusChip.offline(pricesAt: _at));
        expect(
          find.text('Çevrimdışı · kayıtlı veriler · Fiyatlar: 20.10.2026 18:40'),
          findsOneWidget,
        );
        expect(chipBg(tester), c.track);
      });

      testWidgets('stale', (tester) async {
        await pump(tester, StatusChip.stale(pricesAt: _at));
        expect(find.text('Fiyatlar eski · 20.10.2026 18:40 itibarıyla'), findsOneWidget);
        expect(chipBg(tester), c.negativeBg);
      });

      testWidgets('failed', (tester) async {
        await pump(tester, StatusChip.failed(pricesAt: _at, failedCount: 2));
        expect(find.text('Fiyatlar: 18:40 · 2 varlığın fiyatı alınamadı'), findsOneWidget);
        expect(chipBg(tester), c.negativeBg);
      });
    });

    group('GainText (${brightness.name})', () {
      Future<void> pump(WidgetTester tester, Widget w) =>
          tester.pumpWidget(_app(w, brightness: brightness));

      testWidgets('positive amount and percent', (tester) async {
        await pump(tester, const GainText(amount: 148659.38, percent: 0.307));
        expect(find.text('+148.659,38 ₺ (+30,7 %)'), findsOneWidget);
        expect(_color(tester, '+148.659,38 ₺ (+30,7 %)'), c.positive);
      });

      testWidgets('negative uses the true minus and the loss colour', (tester) async {
        await pump(tester, const GainText(percent: -0.009));
        expect(find.text('${minus}0,9 %'), findsOneWidget);
        expect(find.text('-0,9 %'), findsNothing);
        expect(_color(tester, '${minus}0,9 %'), c.negative);
      });

      testWidgets('zero reads as +0,0 % in the gain colour', (tester) async {
        await pump(tester, const GainText(percent: 0));
        expect(_color(tester, '+0,0 %'), c.positive);
      });

      testWidgets('amount in another unit with a prefix', (tester) async {
        await pump(
          tester,
          const GainText(amount: -12.5, unit: DisplayUnit.usd, prefix: 'Gerçekleşmemiş '),
        );
        expect(_color(tester, 'Gerçekleşmemiş ${minus}12,50 \$'), c.negative);
      });

      testWidgets('unknown gain says Hesaplanamıyor in the neutral colour', (tester) async {
        await pump(tester, const GainText());
        expect(_color(tester, 'Hesaplanamıyor'), c.inkFaint);
      });

      testWidgets('unavailable cell shows the reason', (tester) async {
        await pump(tester, const GainUnavailable(reason: 'TÜFE verisi dönemi kapsamıyor.'));
        expect(_color(tester, 'Hesaplanamıyor'), c.inkFaint);
        expect(_color(tester, 'TÜFE verisi dönemi kapsamıyor.'), c.inkMuted);
      });
    });

    group('CountUpText (${brightness.name})', () {
      Widget counter(double value, {Object? restartKey}) => _app(
        CountUpText(value: value, format: tl, restartKey: restartKey),
        brightness: brightness,
      );

      testWidgets('shows the first value without animating', (tester) async {
        await tester.pumpWidget(counter(100));
        expect(find.text(tl(100)), findsOneWidget);
        expect(tester.hasRunningAnimations, isFalse);
      });

      testWidgets('counts from the old value to the new one', (tester) async {
        await tester.pumpWidget(counter(100));
        await tester.pumpWidget(counter(200));
        expect(find.text(tl(100)), findsOneWidget);

        await tester.pump(BirikimMotion.countUpValue ~/ 2);
        final mid = parseNumber(tester.widget<Text>(find.byType(Text)).data!)!;
        expect(mid, inExclusiveRange(100, 200));

        await tester.pump(BirikimMotion.countUpValue ~/ 2);
        expect(find.text(tl(200)), findsOneWidget);
      });

      testWidgets('a change mid-count continues from the shown value', (tester) async {
        await tester.pumpWidget(counter(100));
        await tester.pumpWidget(counter(200));
        await tester.pump(BirikimMotion.countUpValue ~/ 2);
        final shown = tester.widget<Text>(find.byType(Text)).data!;

        await tester.pumpWidget(counter(50));
        expect(find.text(shown), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text(tl(50)), findsOneWidget);
      });

      testWidgets('a restart key counts from 0.82 × the target', (tester) async {
        await tester.pumpWidget(counter(100, restartKey: 'TRY'));
        await tester.pumpWidget(counter(1000, restartKey: 'USD'));
        expect(find.text(tl(820)), findsOneWidget);
        await tester.pump(BirikimMotion.countUpUnit);
        expect(find.text(tl(1000)), findsOneWidget);
      });

      testWidgets('builder variant gets the in-between value', (tester) async {
        await tester.pumpWidget(
          _app(
            CountUpText.builder(value: 7, builder: (context, v) => Text(n0(v))),
            brightness: brightness,
          ),
        );
        expect(find.text('7'), findsOneWidget);
      });
    });
  }
}
