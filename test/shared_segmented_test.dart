import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/birikim_segmented.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _units = [
  BirikimSegment('TRY', '₺ Lira'),
  BirikimSegment('USD', r'$ Dolar'),
  BirikimSegment('XAU', 'Gram altın'),
];

/// Hosts a unit switcher that keeps its own selection, like a screen would.
Widget _app({
  Brightness brightness = Brightness.light,
  String initial = 'TRY',
  ValueChanged<String>? onChanged,
  Color? Function(BirikimColors c, String v)? activeColor,
}) => MaterialApp(
  theme: birikimTheme(brightness),
  home: Scaffold(
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: _Host(initial: initial, onChanged: onChanged, activeColor: activeColor),
    ),
  ),
);

class _Host extends StatefulWidget {
  const _Host({required this.initial, this.onChanged, this.activeColor});

  final String initial;
  final ValueChanged<String>? onChanged;
  final Color? Function(BirikimColors c, String v)? activeColor;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late String _value = widget.initial;

  @override
  Widget build(BuildContext context) => BirikimSegmented<String>(
    segments: _units,
    selected: _value,
    activeColor: widget.activeColor?.call(context.colors, _value),
    onChanged: (v) {
      widget.onChanged?.call(v);
      setState(() => _value = v);
    },
  );
}

/// The sliding thumb: the only decorated box with the inner segment radius.
Finder get _thumb => find.byWidgetPredicate(
  (w) =>
      w is AnimatedContainer &&
      (w.decoration as BoxDecoration?)?.borderRadius ==
          BorderRadius.circular(BirikimRadius.segmentInner),
);

void main() {
  testWidgets('renders every label at the segment height', (tester) async {
    await tester.pumpWidget(_app());
    for (final s in _units) {
      expect(find.text(s.label), findsOneWidget);
    }
    expect(tester.getSize(find.byType(BirikimSegmented<String>)).height, BirikimSize.segment + 6);
  });

  testWidgets('tapping a segment reports its value once', (tester) async {
    final changes = <String>[];
    await tester.pumpWidget(_app(onChanged: changes.add));
    await tester.tap(find.text(r'$ Dolar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(r'$ Dolar'));
    await tester.tap(find.text('Gram altın'));
    await tester.pumpAndSettle();
    expect(changes, ['USD', 'XAU']);
  });

  testWidgets('thumb slides to the selected segment over 280 ms', (tester) async {
    await tester.pumpWidget(_app());
    final start = tester.getCenter(_thumb).dx;
    expect(start, closeTo(tester.getCenter(find.text('₺ Lira')).dx, 1));

    await tester.tap(find.text('Gram altın'));
    await tester.pump();
    await tester.pump(BirikimMotion.unitThumb ~/ 4);
    final mid = tester.getCenter(_thumb).dx;
    final end = tester.getCenter(find.text('Gram altın')).dx;
    expect(mid, greaterThan(start));
    expect(mid, lessThan(end - 1));

    await tester.pump(BirikimMotion.unitThumb);
    expect(tester.getCenter(_thumb).dx, closeTo(end, 1));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('marks the selected segment in semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(initial: 'USD'));
    expect(
      tester.getSemantics(find.text(r'$ Dolar')),
      matchesSemantics(
        label: r'$ Dolar',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('₺ Lira')),
      matchesSemantics(
        label: '₺ Lira',
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  for (final brightness in Brightness.values) {
    final c = brightness == Brightness.dark ? BirikimColors.dark : BirikimColors.light;

    testWidgets('uses the ${brightness.name} theme colours', (tester) async {
      await tester.pumpWidget(_app(brightness: brightness));
      final track = tester.widget<Container>(
        find
            .descendant(of: find.byType(BirikimSegmented<String>), matching: find.byType(Container))
            .first,
      );
      expect((track.decoration! as BoxDecoration).color, c.track);
      expect(
        (tester.widget<AnimatedContainer>(_thumb).decoration! as BoxDecoration).color,
        c.surface,
      );
      expect(DefaultTextStyle.of(tester.element(find.text('₺ Lira'))).style.color, c.ink);
      expect(DefaultTextStyle.of(tester.element(find.text(r'$ Dolar'))).style.color, c.inkMuted);
    });

    testWidgets('coloured thumb uses onInk for the selected label (${brightness.name})', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(brightness: brightness, activeColor: (c, v) => v == 'TRY' ? c.ink : c.negative),
      );
      Color? labelColor(String text) =>
          DefaultTextStyle.of(tester.element(find.text(text))).style.color;

      expect(labelColor('₺ Lira'), c.onInk);
      expect(labelColor(r'$ Dolar'), c.inkMuted);

      await tester.tap(find.text(r'$ Dolar'));
      await tester.pumpAndSettle();
      expect(
        (tester.widget<AnimatedContainer>(_thumb).decoration! as BoxDecoration).color,
        c.negative,
      );
      expect(labelColor(r'$ Dolar'), c.onInk);
      expect(labelColor('₺ Lira'), c.inkMuted);
    });
  }
}
