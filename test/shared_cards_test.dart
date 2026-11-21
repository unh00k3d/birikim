import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/birikim_card.dart';
import 'package:birikim/ui/shared/birikim_row.dart';
import 'package:birikim/ui/shared/section_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: birikimTheme(brightness),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(20), child: child),
  ),
);

/// 1 dp lines drawn by [DividedColumn].
Finder _dividers(BirikimColors c) => find.byWidgetPredicate(
  (w) => w is Container && w.color == c.divider && w.constraints?.maxHeight == 1,
);

void main() {
  group('SectionHeader', () {
    testWidgets('shows the title upper-cased with Turkish rules and the trailing text', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const SectionHeader(title: 'Altın ve madenler', trailing: '159.030,00 ₺')),
      );
      expect(find.text('ALTIN VE MADENLER'), findsOneWidget);
      expect(find.text('159.030,00 ₺'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('ALTIN VE MADENLER')).style!.color,
        BirikimColors.light.inkFaint,
      );
    });

    test('trUpper keeps the dotted İ', () {
      expect(trUpper('Yönetici'), 'YÖNETİCİ');
      expect(trUpper('Görünüm'), 'GÖRÜNÜM');
    });
  });

  group('BirikimListRow', () {
    testWidgets('renders title, sub-line, value and secondary value', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimListRow(
            title: 'Çeyrek altın',
            subtitle: '6 adet · ort. 6.793,33 ₺',
            value: '62.880,00 ₺',
            secondary: '+54,3 %',
          ),
        ),
      );
      for (final s in ['Çeyrek altın', '6 adet · ort. 6.793,33 ₺', '62.880,00 ₺', '+54,3 %']) {
        expect(find.text(s), findsOneWidget);
      }
    });

    testWidgets('puts the badge between the text and the value', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimListRow(
            title: 'Gram altın',
            subtitle: '15 gram elde',
            badge: Text('Portföyde'),
            value: '6.410,00 ₺',
          ),
        ),
      );
      final badge = tester.getCenter(find.text('Portföyde')).dx;
      expect(badge, greaterThan(tester.getCenter(find.text('Gram altın')).dx));
      expect(badge, lessThan(tester.getCenter(find.text('6.410,00 ₺')).dx));
    });

    testWidgets('calls onTap when tapped', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(BirikimListRow(title: 'Gram altın', value: '96.150,00 ₺', onTap: () => taps++)),
      );
      await tester.tap(find.text('96.150,00 ₺'));
      expect(taps, 1);
    });

    testWidgets('static row has no ink layer', (tester) async {
      await tester.pumpWidget(_app(const BirikimListRow(title: 'Bitcoin')));
      expect(find.byType(InkWell), findsNothing);
    });
  });

  group('BirikimRowCard', () {
    testWidgets('puts dividers between rows only', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimRowCard(
            children: [
              BirikimSettingRow(title: '₺ Lira', value: '✓'),
              BirikimSettingRow(title: r'$ Dolar'),
              BirikimSettingRow(title: 'Koyu tema', value: 'Kapalı'),
            ],
          ),
        ),
      );
      expect(_dividers(BirikimColors.light), findsNWidgets(2));
    });

    testWidgets('a single row has no divider', (tester) async {
      await tester.pumpWidget(
        _app(const BirikimRowCard(children: [BirikimSettingRow(title: 'Çıkış yap')])),
      );
      expect(_dividers(BirikimColors.light), findsNothing);
    });

    testWidgets('open list can end with a divider', (tester) async {
      await tester.pumpWidget(
        _app(
          const DividedColumn(
            dividerAfterLast: true,
            children: [
              BirikimLegendRow(
                color: AssetTypeColors.gold,
                label: 'Altın',
                value: '159.030,00 ₺',
                share: '25,1 %',
              ),
              BirikimLegendRow(
                color: AssetTypeColors.fx,
                label: 'Döviz',
                value: '210.825,00 ₺',
                share: '33,3 %',
              ),
            ],
          ),
        ),
      );
      expect(_dividers(BirikimColors.light), findsNWidgets(2));
    });

    testWidgets('setting row calls onTap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _app(
          BirikimRowCard(
            children: [
              BirikimSettingRow(title: 'Şifre değiştir', value: '›', onTap: () => tapped = true),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Şifre değiştir'));
      expect(tapped, isTrue);
    });
  });

  group('BirikimStatGrid', () {
    testWidgets('lays stats out two per line and tints the highlighted cell', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimStatGrid(
            stats: [
              BirikimStat(label: 'Birim fiyat', value: '10.480,00 ₺', note: 'Bugün 14:02'),
              BirikimStat(label: 'Ortalama maliyet', value: '6.793,33 ₺'),
              BirikimStat(label: 'Reel getiri', value: '+10.330,86 ₺', highlighted: true),
            ],
          ),
        ),
      );
      final first = tester.getTopLeft(find.text('Birim fiyat'));
      expect(tester.getTopLeft(find.text('Ortalama maliyet')).dy, first.dy);
      expect(tester.getTopLeft(find.text('Reel getiri')).dy, greaterThan(first.dy));
      expect(find.text('Bugün 14:02'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is ColoredBox && w.color == BirikimColors.light.surfaceHighlight,
        ),
        findsOneWidget,
      );
    });
  });

  group('themes', () {
    for (final b in Brightness.values) {
      testWidgets('card uses the ${b.name} surface and border', (tester) async {
        await tester.pumpWidget(_app(const BirikimCard(child: Text('İçerik')), brightness: b));
        final c = b == Brightness.dark ? BirikimColors.dark : BirikimColors.light;
        final box = tester.widget<Container>(
          find.descendant(of: find.byType(BirikimCard), matching: find.byType(Container)).first,
        );
        final deco = box.decoration! as BoxDecoration;
        expect(deco.color, c.surface);
        expect(
          ((box.foregroundDecoration! as BoxDecoration).border! as Border).top.color,
          c.border,
        );
        expect(tester.widget<Text>(find.text('İçerik')).data, 'İçerik');
      });

      testWidgets('row text follows the ${b.name} theme', (tester) async {
        await tester.pumpWidget(
          _app(
            const BirikimListRow(title: 'Bitcoin', subtitle: '0,015 BTC'),
            brightness: b,
          ),
        );
        final c = b == Brightness.dark ? BirikimColors.dark : BirikimColors.light;
        expect(tester.widget<Text>(find.text('Bitcoin')).style!.color, c.ink);
        expect(tester.widget<Text>(find.text('0,015 BTC')).style!.color, c.inkMuted);
      });
    }
  });
}
