import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/birikim_button.dart';
import 'package:birikim/ui/shared/birikim_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child, {PreferredSizeWidget? appBar}) => MaterialApp(
  theme: birikimTheme(Brightness.light),
  home: Scaffold(
    appBar: appBar,
    body: Padding(padding: const EdgeInsets.all(20), child: child),
  ),
);

void main() {
  group('BirikimButton', () {
    testWidgets('calls onPressed when tapped', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(BirikimButton(label: 'Kaydet', onPressed: () => taps++)));
      await tester.tap(find.text('Kaydet'));
      expect(taps, 1);
    });

    testWidgets('is 54 dp high and full width', (tester) async {
      await tester.pumpWidget(_app(BirikimButton(label: 'Kaydet', onPressed: () {})));
      final size = tester.getSize(find.byType(BirikimButton));
      expect(size.height, BirikimSize.buttonPrimary);
      expect(size.width, 800 - 40);
    });

    testWidgets('does nothing and is marked disabled without onPressed', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(_app(const BirikimButton(label: 'Kaydet', onPressed: null)));
      await tester.tap(find.text('Kaydet'), warnIfMissed: false);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Kaydet')),
        matchesSemantics(label: 'Kaydet', isButton: true, hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    });

    testWidgets('variants use the theme colours', (tester) async {
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              BirikimButton.danger(label: 'Sil', onPressed: () {}),
              BirikimButton.text(label: 'Şifremi unuttum', onPressed: () {}),
            ],
          ),
        ),
      );
      final c = BirikimColors.light;
      final dangerBox = tester.widget<Container>(
        find.descendant(of: find.byType(BirikimButton).first, matching: find.byType(Container)),
      );
      expect((dangerBox.decoration! as BoxDecoration).color, c.negative);
      expect(tester.widget<Text>(find.text('Şifremi unuttum')).style!.color, c.link);
    });
  });

  group('BirikimTopBar', () {
    testWidgets('back button pops the route', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: birikimTheme(Brightness.light),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    appBar: BirikimTopBar(title: 'Varlık ekle', caption: '1 / 2'),
                  ),
                ),
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      expect(find.text('Varlık ekle'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(tester.getSize(find.byType(BirikimTopBar)).height, BirikimSize.topBar);

      await tester.tap(find.text('←'));
      await tester.pumpAndSettle();
      expect(find.text('Varlık ekle'), findsNothing);
    });

    testWidgets('cancel layout calls onCancel and centres the title', (tester) async {
      var cancelled = false;
      await tester.pumpWidget(
        _app(
          const SizedBox(),
          appBar: BirikimTopBar.cancel(title: 'Alış ekle', onCancel: () => cancelled = true),
        ),
      );
      await tester.tap(find.text('Vazgeç'));
      expect(cancelled, isTrue);
      final titleCentre = tester.getCenter(find.text('Alış ekle')).dx;
      expect(titleCentre, closeTo(400, 2));
    });
  });
}
