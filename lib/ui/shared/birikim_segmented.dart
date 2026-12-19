import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/birikim_theme.dart';
import 'hit_slop.dart';
import 'text_scale.dart';

/// One option of a [BirikimSegmented]: the [value] it stands for and its
/// visible [label].
@immutable
class BirikimSegment<T> {
  const BirikimSegment(this.value, this.label);

  final T value;
  final String label;
}

/// The app's segmented control (design handoff S1, S2, S5): 2–4 equal
/// segments on a `track` fill with a thumb that slides to the selected one
/// over [BirikimMotion.unitThumb].
///
/// - Default: a `surface` thumb with a soft shadow and an `ink` label, as in
///   the S2 unit switcher "₺ Lira | $ Dolar | Gram altın".
/// - Unselected labels are `inkMuted` in both variants.
/// - With [activeColor]: the thumb takes that fill and the selected label
///   turns `onInk`, as in the S5 "Alış | Satış" switch (`ink` for buy,
///   `negative` for sell). A colour change animates along with the slide.
class BirikimSegmented<T> extends StatelessWidget {
  const BirikimSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.activeColor,
    this.height = BirikimSize.segment,
    this.fontSize = 13,
  }) : assert(segments.length >= 2 && segments.length <= 4, 'Use 2 to 4 segments.');

  final List<BirikimSegment<T>> segments;

  /// The value of the selected segment; must match one of [segments].
  final T selected;

  /// Called with the tapped segment's value when it is not already selected.
  final ValueChanged<T> onChanged;

  /// Thumb fill for a coloured selection; null keeps the `surface` thumb.
  final Color? activeColor;

  /// Height of a segment inside the 3 dp track padding: 36 for the unit
  /// switcher ([BirikimSize.segment]), 42 for "Alış | Satış".
  final double height;

  /// Label size: 13 for the unit switcher, 15 for "Alış | Satış".
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final index = segments.indexWhere((s) => s.value == selected);
    final n = segments.length;
    final filled = activeColor != null;

    final thumb = AnimatedAlign(
      alignment: Alignment(index < 0 ? -1 : -1 + 2 * index / (n - 1), 0),
      duration: BirikimMotion.of(context, BirikimMotion.unitThumb),
      curve: BirikimMotion.thumbCurve,
      child: FractionallySizedBox(
        widthFactor: 1 / n,
        heightFactor: 1,
        child: AnimatedOpacity(
          opacity: index < 0 ? 0 : 1,
          duration: BirikimMotion.of(context, BirikimMotion.unitThumb),
          child: AnimatedContainer(
            duration: BirikimMotion.of(context, BirikimMotion.unitThumb),
            curve: BirikimMotion.thumbCurve,
            decoration: BoxDecoration(
              color: activeColor ?? c.surface,
              borderRadius: BorderRadius.circular(BirikimRadius.segmentInner),
              boxShadow: filled ? null : _thumbShadow,
            ),
          ),
        ),
      ),
    );

    // Each segment takes taps over the track padding too, and the whole
    // control at least 48 dp high (in the space around it), without
    // changing what is drawn.
    return HitSlop(
      minSize: const Size(0, kMinInteractiveDimension),
      child: Container(
        decoration: BoxDecoration(
          color: c.track,
          borderRadius: BorderRadius.circular(BirikimRadius.segment),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(padding: const EdgeInsets.all(_trackPad), child: thumb),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _trackPad),
              child: Row(
                children: [
                  for (final (i, s) in segments.indexed)
                    Expanded(
                      child: _Segment(
                        label: s.label,
                        selected: i == index,
                        height: height,
                        // Unselected labels recede so the choice reads at a
                        // glance, not only by the thumb.
                        style: ui(
                          fontSize,
                          FontWeight.w600,
                          i != index
                              ? c.inkMuted
                              : filled
                              ? c.onInk
                              : c.ink,
                        ),
                        onTap: () {
                          if (i == index) return;
                          HapticFeedback.selectionClick();
                          onChanged(s.value);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Track padding around the thumb (prototype `padding: 3px`).
const _trackPad = 3.0;

/// `shadow.segmentThumb` in tokens.json: `0 1px 3px rgba(0,0,0,0.10)`.
const _thumbShadow = [BoxShadow(color: Color(0x1A000000), offset: Offset(0, 1), blurRadius: 3)];

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.height,
    required this.style,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final double height;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: _trackPad),
        // At least [height]; taller with large text.
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Center(
            heightFactor: 1,
            child: AnimatedDefaultTextStyle(
              style: style,
              duration: BirikimMotion.of(context, BirikimMotion.unitThumb),
              curve: BirikimMotion.thumbCurve,
              child: Text(
                label,
                textAlign: TextAlign.center,
                // "Gram altın" wraps rather than losing its end with large text.
                maxLines: isLargeText(context) ? 2 : 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
