import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/birikim_theme.dart';
import '../../domain/models/chart_range.dart';
import 'hit_slop.dart';

/// Vertical scale of a chart (design prototype `paths`): the data's range
/// padded 6 % on each side, drawn between a 10 dp inset at the top and the
/// bottom. [low] and [high] are the data's own extremes, where the
/// gridlines and edge labels sit, so the top label never reads more than
/// the chart's highest value (a last point at the top sits on its line).
class ChartScale {
  factory ChartScale.of(Iterable<double> values, {required double height}) {
    var lo = values.reduce(math.min), hi = values.reduce(math.max);
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    return ChartScale._(lo, hi, height);
  }

  ChartScale._(this.low, this.high, double height)
    : _extra = (high - low) * _pad + (high - low) * (1 + 2 * _pad) * _inset / (height - 2 * _inset);

  /// Lowest and highest value drawn: the bottom and top gridlines.
  final double low, high;

  /// Value between a gridline and the chart's edge: the 6 % padding plus
  /// the inset.
  final double _extra;

  /// Value at the chart's bottom and top edges.
  double get minY => low - _extra;
  double get maxY => high + _extra;

  /// Distance of [value] from the top of a chart [height] high.
  double offsetOf(double value, double height) => (maxY - value) / (maxY - minY) * height;

  static const _pad = 0.06;
  static const _inset = 10.0;
}

/// Crossfades a chart's drawing when [data] changes: another range or mode,
/// a unit switch or new prices (handoff "Motion": chart range / mode, 200 ms
/// ease-in-out). [data] stands for what is drawn, e.g. a hash of the
/// points: a rebuild that draws the same thing (a refresh with unchanged
/// prices) doesn't fade. The new drawing shows at once when animations are
/// disabled.
class ChartCrossfade extends StatelessWidget {
  const ChartCrossfade({super.key, required this.data, required this.child});

  final Object data;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: BirikimMotion.of(context, BirikimMotion.chart),
    switchInCurve: BirikimMotion.chartCurve,
    switchOutCurve: BirikimMotion.chartCurve,
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [...previous, ?current]),
    child: KeyedSubtree(key: ValueKey(data), child: child),
  );
}

/// The 4 dp gold dot with a 2 dp `surface` ring on a chart's last point, at
/// [top] from the chart's top and on its right edge. It glides to a new
/// position over [BirikimMotion.chart] while the path crossfades.
class ChartEndDot extends StatelessWidget {
  const ChartEndDot({super.key, required this.top});

  final double top;

  static const _radius = 4.0, _ring = 2.0, _size = 2 * (_radius + _ring);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedPositioned(
      duration: BirikimMotion.of(context, BirikimMotion.chart),
      curve: BirikimMotion.chartCurve,
      right: -_size / 2,
      top: top - _size / 2,
      width: _size,
      height: _size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.gold,
          shape: BoxShape.circle,
          border: Border.all(color: c.surface, width: _ring),
        ),
      ),
    );
  }
}

/// A max or min label at the right end of a gridline: 11/500 `inkFaint` on
/// the card's `surface`, so the line stops short of it.
class ChartEdgeLabel extends StatelessWidget {
  const ChartEdgeLabel(this.text, {super.key, required this.top});

  final String text;

  /// The top gridline's label; else the bottom one's.
  final bool top;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Positioned(
      right: 0,
      top: top ? -6 : null,
      bottom: top ? null : 2,
      child: ColoredBox(
        color: c.surface,
        child: Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(text, style: ui(11, FontWeight.w500, c.inkFaint)),
        ),
      ),
    );
  }
}

/// "1A 3A 6A 1Y Tümü" under a chart (S2 and S3): equal buttons 32 high,
/// the selected one on a `track` fill. Each takes taps over 48 dp, in the
/// space above and below the row, which the caller must leave free (8 dp,
/// [ChartRangeBar.slop]).
class ChartRangeBar extends StatelessWidget {
  const ChartRangeBar({super.key, required this.selected, required this.onChanged});

  final ChartRange selected;
  final ValueChanged<ChartRange> onChanged;

  /// How far the hit area reaches above and below the drawn buttons.
  static const slop = (kMinInteractiveDimension - _height) / 2;

  static const _height = 32.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return HitSlop(
      margin: const EdgeInsets.symmetric(vertical: slop),
      child: Row(
        children: [
          for (final (i, r) in ChartRange.values.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: HitSlop(
                minSize: const Size(0, kMinInteractiveDimension),
                child: ChartToggleButton(
                  label: r.code,
                  semanticsLabel: _spoken(r),
                  selected: r == selected,
                  height: _height,
                  radius: 8,
                  fill: c.track,
                  foreground: c.ink,
                  onTap: () => onChanged(r),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a screen reader says for a range button: "1A" would be spelt out.
String _spoken(ChartRange r) => switch (r) {
  ChartRange.month1 => '1 ay',
  ChartRange.month3 => '3 ay',
  ChartRange.month6 => '6 ay',
  ChartRange.year1 => '1 yıl',
  ChartRange.all => 'Tümü',
};

/// One button of a chart's range bar or mode toggle: a selectable,
/// mutually exclusive choice with a selection haptic.
class ChartToggleButton extends StatelessWidget {
  const ChartToggleButton({
    super.key,
    required this.label,
    required this.selected,
    required this.height,
    required this.radius,
    required this.fill,
    required this.foreground,
    required this.onTap,
    this.idleForeground,
    this.semanticsLabel,
    this.padding = EdgeInsets.zero,
    this.margin = EdgeInsets.zero,
  });

  final String label;

  /// What a screen reader says; defaults to [label].
  final String? semanticsLabel;
  final bool selected;
  final double height, radius;

  /// Background and label colour when selected.
  final Color fill, foreground;

  /// Label colour when not selected; defaults to [foreground].
  final Color? idleForeground;
  final EdgeInsets padding;

  /// Space around the drawn button that still takes taps, e.g. a toggle's
  /// track padding.
  final EdgeInsets margin;
  final VoidCallback onTap;

  void _tap() {
    if (selected) return;
    HapticFeedback.selectionClick();
    onTap();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: semanticsLabel ?? label,
    onTap: _tap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: Container(
        constraints: BoxConstraints(minHeight: height, minWidth: kMinInteractiveDimension),
        padding: padding,
        margin: margin,
        decoration: BoxDecoration(
          color: selected ? fill : Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          // "Tümü" shrinks a little at 2x text on a narrow phone rather
          // than breaking.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: ui(12, FontWeight.w600, selected ? foreground : idleForeground ?? foreground),
            ),
          ),
        ),
      ),
    ),
  );
}
