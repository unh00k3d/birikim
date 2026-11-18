import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/birikim_button.dart';
import 'package:birikim/ui/shared/birikim_toast.dart';
import 'package:birikim/ui/shared/confirm_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// An app with one button that runs [onTap] with a context under the navigator.
Widget _app(void Function(BuildContext) onTap, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: birikimTheme(brightness),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(onPressed: () => onTap(context), child: const Text('aç')),
          ),
        ),
      ),
    );

BirikimButton _button(WidgetTester tester, String label) =>
    tester.widget<BirikimButton>(find.widgetWithText(BirikimButton, label));

void main() {
  for (final brightness in Brightness.values) {
    group('showConfirmSheet (${brightness.name})', () {
      Future<List<bool>> open(WidgetTester tester, {String? word}) async {
        final results = <bool>[];
        await tester.pumpWidget(
          _app(
            (context) => showConfirmSheet(
              context,
              title: 'Varlık silinsin mi?',
              body: 'Bu işlem geri alınamaz.',
              confirmLabel: 'Varlığı sil',
              confirmWord: word,
            ).then(results.add),
            brightness: brightness,
          ),
        );
        await tester.tap(find.text('aç'));
        await tester.pumpAndSettle();
        return results;
      }

      testWidgets('returns true on confirm', (tester) async {
        final results = await open(tester);
        expect(find.text('Varlık silinsin mi?'), findsOneWidget);
        final c = brightness == Brightness.dark ? BirikimColors.dark : BirikimColors.light;
        expect(_button(tester, 'Varlığı sil').variant, BirikimButtonVariant.danger);
        expect(tester.widget<Text>(find.text('Varlık silinsin mi?')).style!.color, c.ink);

        await tester.tap(find.text('Varlığı sil'));
        await tester.pumpAndSettle();
        expect(results, [true]);
        expect(find.text('Varlık silinsin mi?'), findsNothing);
      });

      testWidgets('returns false on cancel', (tester) async {
        final results = await open(tester);
        await tester.tap(find.text('Vazgeç'));
        await tester.pumpAndSettle();
        expect(results, [false]);
      });

      testWidgets('returns false when the scrim is tapped', (tester) async {
        final results = await open(tester);
        await tester.tapAt(const Offset(400, 40));
        await tester.pumpAndSettle();
        expect(results, [false]);
        expect(find.text('Varlık silinsin mi?'), findsNothing);
      });

      testWidgets('type-to-confirm enables the action only for the word', (tester) async {
        final results = await open(tester, word: 'SİL');
        expect(_button(tester, 'Varlığı sil').onPressed, isNull);

        await tester.tap(find.text('Varlığı sil'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(results, isEmpty);

        for (final wrong in ['S', 'Sİ', 'SIL', 'SİLL']) {
          await tester.enterText(find.byType(TextField), wrong);
          await tester.pump();
          expect(_button(tester, 'Varlığı sil').onPressed, isNull, reason: wrong);
        }

        await tester.enterText(find.byType(TextField), 'SİL');
        await tester.pump();
        expect(_button(tester, 'Varlığı sil').onPressed, isNotNull);

        await tester.tap(find.text('Varlığı sil'));
        await tester.pumpAndSettle();
        expect(results, [true]);
      });
    });

    group('showBirikimToast (${brightness.name})', () {
      testWidgets('appears and dismisses itself after the dwell', (tester) async {
        await tester.pumpWidget(
          _app((context) => showBirikimToast(context, 'Kaydedildi'), brightness: brightness),
        );
        await tester.tap(find.text('aç'));
        await tester.pump();
        await tester.pump(BirikimMotion.toastIn);
        expect(find.text('Kaydedildi'), findsOneWidget);
        expect(find.text('✓'), findsOneWidget);
        final c = brightness == Brightness.dark ? BirikimColors.dark : BirikimColors.light;
        expect(tester.widget<Text>(find.text('Kaydedildi')).style!.color, c.onInk);

        await tester.pump(BirikimMotion.toastDwell - BirikimMotion.toastIn);
        expect(find.text('Kaydedildi'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('Kaydedildi'), findsNothing);
      });

      testWidgets('a new toast replaces the current one', (tester) async {
        var n = 0;
        await tester.pumpWidget(
          _app((context) => showBirikimToast(context, 'Mesaj ${++n}', success: false)),
        );
        await tester.tap(find.text('aç'));
        await tester.pump(BirikimMotion.toastIn);
        await tester.tap(find.text('aç'));
        await tester.pump(BirikimMotion.toastIn);
        expect(find.text('Mesaj 1'), findsNothing);
        expect(find.text('Mesaj 2'), findsOneWidget);
        expect(find.text('✓'), findsNothing);
        await tester.pump(BirikimMotion.toastDwell);
        await tester.pumpAndSettle();
        expect(find.text('Mesaj 2'), findsNothing);
      });
    });
  }
}
