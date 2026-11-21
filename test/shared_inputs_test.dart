import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/birikim_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) => MaterialApp(
  theme: birikimTheme(brightness),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(20), child: child),
  ),
);

/// Border colour of the 52 dp box inside the first field.
Color _borderColour(WidgetTester tester) {
  final box = tester.widget<Container>(
    find.descendant(of: find.byType(BirikimTextField).first, matching: find.byType(Container)),
  );
  return ((box.decoration! as BoxDecoration).border! as Border).top.color;
}

void main() {
  group('BirikimTextField', () {
    testWidgets('shows label, hint and suffix; box is 52 dp high', (tester) async {
      await tester.pumpWidget(
        _app(const BirikimTextField(label: 'E-posta', hint: 'ornek@eposta.com', suffix: '%')),
      );
      expect(find.text('E-posta'), findsOneWidget);
      expect(find.text('ornek@eposta.com'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      final box = find.descendant(
        of: find.byType(BirikimTextField),
        matching: find.byType(Container),
      );
      expect(tester.getSize(box).height, BirikimSize.input);
    });

    testWidgets('without a label it is just the box', (tester) async {
      await tester.pumpWidget(_app(const BirikimTextField(hint: 'Ara: BTC, Ethereum…')));
      // The hint is the only text: no label above the box.
      expect(find.byType(Text), findsOneWidget);
      expect(find.text('Ara: BTC, Ethereum…'), findsOneWidget);
      expect(tester.getSize(find.byType(BirikimTextField)).height, BirikimSize.input);
    });

    testWidgets('border turns gold on focus', (tester) async {
      await tester.pumpWidget(_app(const BirikimTextField(label: 'E-posta')));
      expect(_borderColour(tester), BirikimColors.light.borderInput);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(_borderColour(tester), BirikimColors.light.gold);
    });

    testWidgets('error state shows the message and a negative border', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimTextField(
            label: 'E-posta',
            helper: 'İpucu',
            errorText: 'Geçerli bir e-posta adresi girin.',
          ),
        ),
      );
      expect(find.text('Geçerli bir e-posta adresi girin.'), findsOneWidget);
      expect(find.text('İpucu'), findsNothing);
      expect(_borderColour(tester), BirikimColors.light.negative);
      expect(
        tester.widget<Text>(find.text('Geçerli bir e-posta adresi girin.')).style!.color,
        BirikimColors.light.negative,
      );
    });

    testWidgets('dark theme uses the dark tokens', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimTextField(label: 'Ad soyad', errorText: 'Hata'),
          brightness: Brightness.dark,
        ),
      );
      final c = BirikimColors.dark;
      expect(_borderColour(tester), c.negative);
      expect(tester.widget<Text>(find.text('Ad soyad')).style!.color, c.inkMuted);
      final box = tester.widget<Container>(
        find.descendant(of: find.byType(BirikimTextField), matching: find.byType(Container)),
      );
      expect((box.decoration! as BoxDecoration).color, c.surface);
    });
  });

  group('BirikimNumberField', () {
    testWidgets('parses Turkish numbers and uses a decimal keyboard', (tester) async {
      final values = <double?>[];
      await tester.pumpWidget(
        _app(BirikimNumberField(label: 'Birim fiyat (₺)', onChanged: values.add)),
      );
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, const TextInputType.numberWithOptions(decimal: true));

      await tester.enterText(find.byType(TextField), '5.650,25');
      await tester.enterText(find.byType(TextField), '10.480');
      await tester.enterText(find.byType(TextField), '');
      expect(values, [5650.25, 10480.0, null]);
    });

    testWidgets('drops characters that are not part of a number', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(BirikimNumberField(label: 'Miktar (gr)', controller: controller)),
      );
      await tester.enterText(find.byType(TextField), '12a,5 gr');
      expect(controller.text, '12,5');
    });

    testWidgets('shows the error state in dark theme', (tester) async {
      await tester.pumpWidget(
        _app(
          const BirikimNumberField(label: 'Miktar (adet)', errorText: ''),
          brightness: Brightness.dark,
        ),
      );
      expect(_borderColour(tester), BirikimColors.dark.negative);
    });
  });
}
