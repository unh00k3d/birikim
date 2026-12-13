import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';
import 'birikim_card.dart';
import 'hit_slop.dart';
import 'text_scale.dart';

/// Two-line list row with a value column on the right (design handoff S2
/// "Varlıklar", S3 "İşlemler"). Put several in a [BirikimRowCard].
///
/// Everything is pre-formatted text: the row never formats numbers itself.
class BirikimListRow extends StatelessWidget {
  const BirikimListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.note,
    this.noteColor,
    this.value,
    this.secondary,
    this.secondaryColor,
    this.leading,
    this.leadingWidth,
    this.badge,
    this.onTap,
    this.dense = false,
    this.valueOpacity,
    this.semanticsLabel,
    this.tapHint,
  });

  /// Holding name (15/600), or "{qty} × {price}" when [dense].
  final String title;

  /// "6 adet · ort. 6.793,33 ₺" (13/500 `inkMuted`), or the transaction meta.
  final String? subtitle;

  /// Optional third line (12/600), e.g. "Fiyat alınamadı · …" in `negative`
  /// or "Senkronizasyon bekliyor" in `link`. Defaults to `negative`.
  final String? note;
  final Color? noteColor;

  /// Right column: the value (15/600) and below it, e.g., the gain % (13/600).
  final String? value;
  final String? secondary;

  /// Colour of [secondary]; use `context.colors.gain(x)`. Defaults to `inkMuted`.
  final Color? secondaryColor;

  /// Optional widget before the text, e.g. the "Alış"/"Satış" chip.
  final Widget? leading;

  /// Width [leading] takes, so the row can tell whether the value column
  /// still fits beside the text. Without it, a row with [leading] keeps
  /// the value column beside the text until the text is large.
  final double? leadingWidth;

  /// Optional chip between the text and the value column, e.g. the S4
  /// "Portföyde" (11/700 on `goldTint`).
  final String? badge;

  /// Null makes the row static.
  final VoidCallback? onTap;

  /// Transaction layout: 14/12 text, top-aligned, no secondary value.
  final bool dense;

  /// Fades [value], e.g. the S2 pulse while prices refresh (RefreshPulse).
  final Animation<double>? valueOpacity;

  /// Replaces what a screen reader says for the row, e.g. to put words
  /// around bare figures ("değer …, getiri …").
  final String? semanticsLabel;

  /// What a screen reader says the tap does, e.g. "Düzenle".
  final String? tapHint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final titleSize = dense ? 14.0 : 15.0;
    final subSize = dense ? 12.0 : 13.0;
    final titleStyle = ui(titleSize, FontWeight.w600, c.ink);
    final subtitleStyle = ui(subSize, FontWeight.w500, c.inkMuted);
    final valueStyle = ui(titleSize, FontWeight.w600, c.ink);
    final secondaryStyle = ui(subSize, FontWeight.w600, secondaryColor ?? c.inkMuted);
    final badgeStyle = ui(11, FontWeight.w700, c.goldTintInk);
    final texts = [
      Text(title, style: titleStyle),
      if (subtitle != null) Text(subtitle!, style: subtitleStyle),
      if (note != null) Text(note!, style: ui(12, FontWeight.w600, noteColor ?? c.negative)),
    ];
    final values = <Widget>[
      if (value != null)
        FadeTransition(
          opacity: valueOpacity ?? kAlwaysCompleteAnimation,
          child: Text(value!, style: valueStyle),
        ),
      if (secondary != null) Text(secondary!, style: secondaryStyle),
    ];
    final chip = badge == null
        ? null
        : Container(
            padding: _badgePad,
            decoration: BoxDecoration(
              color: c.goldTint,
              borderRadius: BorderRadius.circular(BirikimRadius.chip),
            ),
            child: Text(badge!, style: badgeStyle),
          );

    /// Whether the value column (and badge) fit beside the text without
    /// breaking a word of the title or subtitle in two.
    bool fitsBeside(double width) {
      if (isLargeText(context)) return false;
      if ((leading != null && leadingWidth == null) || (chip == null && values.isEmpty)) {
        return true;
      }
      final scaler = MediaQuery.textScalerOf(context);
      double measure(String text, TextStyle style) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final w = painter.width;
        painter.dispose();
        return w;
      }

      double longestWord(String? text, TextStyle style) =>
          (text ?? '').split(' ').fold(0.0, (w, word) => math.max(w, measure(word, style)));
      final parts = [
        ?leadingWidth,
        math.max(longestWord(title, titleStyle), longestWord(subtitle, subtitleStyle)),
        if (badge != null) measure(badge!, badgeStyle) + _badgePad.horizontal,
        if (values.isNotEmpty)
          math.max(
            value == null ? 0.0 : measure(value!, valueStyle),
            secondary == null ? 0.0 : measure(secondary!, secondaryStyle),
          ),
      ];
      final needed = parts.fold(0.0, (a, b) => a + b) + BirikimSpace.fieldGap * (parts.length - 1);
      return needed <= width;
    }

    return _RowTap(
      onTap: onTap,
      tapHint: tapHint,
      label: semanticsLabel,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BirikimSpace.rowPadX,
          vertical: BirikimSpace.rowPadY,
        ),
        child: LayoutBuilder(
          builder: (context, box) => !fitsBeside(box.maxWidth)
              // Large text or a narrow screen: the value column goes under the
              // title, so neither squeezes the other.
              ? Row(
                  spacing: BirikimSpace.fieldGap,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ?leading,
                    Expanded(
                      child: Column(
                        spacing: _lineGap,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [...texts, ?chip, ...values],
                      ),
                    ),
                  ],
                )
              : Row(
                  spacing: BirikimSpace.fieldGap,
                  crossAxisAlignment: dense ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                  children: [
                    ?leading,
                    Expanded(
                      child: Column(
                        spacing: _lineGap,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: texts,
                      ),
                    ),
                    ?chip,
                    if (value != null || secondary != null)
                      Column(
                        spacing: _lineGap,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: values,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Settings row (design handoff S6): title 15/600, optional 12 sub-line in
/// `inkFaint`, and a short value on the right ("Kapalı", "14:02", "✓", "›").
class BirikimSettingRow extends StatelessWidget {
  const BirikimSettingRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.trailingWidth,
    this.titleColor,
    this.onTap,
    this.selected,
  });

  final String title;
  final String? subtitle;
  final String? value;

  /// Marks the row as one choice of a set (the S6 units): screen readers
  /// say "selected" instead of reading the "✓" [value]. Null for other rows.
  final bool? selected;

  /// A control in place of [value], e.g. the S6 "Tema" segmented control.
  final Widget? trailing;

  /// Width of [trailing] beside the title. When the title doesn't fit next
  /// to it (large text, a narrow screen), [trailing] goes under the title,
  /// full width.
  final double? trailingWidth;

  /// Defaults to `ink`; `negative` for "Hesabı ve tüm verileri sil".
  final Color? titleColor;

  /// Null makes the row static.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final titleStyle = ui(15, FontWeight.w600, titleColor ?? c.ink);
    return _RowTap(
      onTap: onTap,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BirikimSpace.rowPadX,
          vertical: BirikimSpace.rowPadY,
        ),
        // A [trailing] control may take taps in the row's padding (the
        // 34 dp theme control reaches 48 dp this way).
        child: HitSlop(
          margin: trailing == null
              ? EdgeInsets.zero
              : const EdgeInsets.symmetric(vertical: BirikimSpace.rowPadY),
          child: LayoutBuilder(
            builder: (context, box) {
              final stacked = trailing != null && !_fitsBeside(context, titleStyle, box.maxWidth);
              final valueStyle = ui(14, FontWeight.w500, c.inkMuted);
              // A long value (e.g. "TÜFE: Eylül 2026") goes under the title
              // when a word of the title would break beside it.
              final valueUnder =
                  value != null && !_valueFits(context, titleStyle, valueStyle, box.maxWidth);
              final valueText = value == null
                  ? null
                  : ExcludeSemantics(
                      excluding: selected != null,
                      child: Text(
                        value!,
                        style: valueStyle,
                        textAlign: valueUnder ? TextAlign.left : TextAlign.right,
                      ),
                    );
              final row = Row(
                spacing: BirikimSpace.fieldGap,
                children: [
                  Expanded(
                    child: Column(
                      spacing: 2,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: titleStyle),
                        if (subtitle != null)
                          Text(subtitle!, style: ui(12, FontWeight.w400, c.inkFaint, height: 1.35)),
                        if (valueUnder) valueText!,
                      ],
                    ),
                  ),
                  if (valueText != null && !valueUnder) valueText,
                  if (trailing != null && !stacked) SizedBox(width: trailingWidth, child: trailing),
                ],
              );
              if (!stacked) return row;
              return Column(
                spacing: BirikimSpace.fieldGap,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [row, trailing!],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Whether [value] fits beside the title without breaking a title word.
  bool _valueFits(BuildContext context, TextStyle titleStyle, TextStyle valueStyle, double width) {
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final word = title.split(' ').fold(0.0, (w, t) => math.max(w, measure(t, titleStyle)));
    return word + BirikimSpace.fieldGap + measure(value!, valueStyle) <= width;
  }

  /// Whether the title fits on one line beside [trailingWidth].
  bool _fitsBeside(BuildContext context, TextStyle titleStyle, double width) {
    if (isLargeText(context)) return false;
    if (trailingWidth == null) return true;
    final painter = TextPainter(
      text: TextSpan(text: title, style: DefaultTextStyle.of(context).style.merge(titleStyle)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final fits = painter.width + BirikimSpace.fieldGap + trailingWidth! <= width;
    painter.dispose();
    return fits;
  }
}

/// Allocation row (design handoff S2 "Dağılım"): a colour square, the type
/// name, the amount in `inkMuted` and the share right-aligned. Not boxed:
/// stack them in a [DividedColumn] with `dividerAfterLast`.
class BirikimLegendRow extends StatelessWidget {
  const BirikimLegendRow({
    super.key,
    required this.color,
    required this.label,
    required this.value,
    required this.share,
  });

  /// From [AssetTypeColors].
  final Color color;
  final String label;
  final String value;
  final String share;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = ui(14, FontWeight.w500, c.ink);
    // Type, amount and share are read as one line.
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: _legendPadY),
        child: Row(
          spacing: BirikimSpace.gridGap,
          children: [
            Container(
              width: _swatch,
              height: _swatch,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(_swatchRadius),
              ),
            ),
            // Large text: the amount goes under the type name.
            if (isLargeText(context))
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: style),
                    Text(value, style: style.copyWith(color: c.inkMuted)),
                  ],
                ),
              )
            else ...[
              Expanded(child: Text(label, style: style)),
              Text(value, style: style.copyWith(color: c.inkMuted)),
            ],
            // At least 52 dp, so shares line up; wider when the text is
            // larger, so "23,8 %" never breaks.
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: _shareWidth),
              child: Text(
                share,
                style: style.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One cell of a [BirikimStatGrid].
@immutable
class BirikimStat {
  const BirikimStat({
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
    this.valueSemantics,
    this.highlighted = false,
  });

  /// "Birim fiyat" (12/500 `inkMuted`).
  final String label;

  /// Pre-formatted value (15/600).
  final String value;

  /// Optional 11 dp note in `inkFaint`, e.g. "Bugün 14:02".
  final String? note;

  /// Defaults to `ink`; use `context.colors.gain(x)` for gains.
  final Color? valueColor;

  /// What a screen reader says for [value]; empty to skip it when the note
  /// says it all. Defaults to [value], with "—" read as "hesaplanamadı".
  final String? valueSemantics;

  /// Tints the cell `surfaceHighlight` — the "Reel getiri" cell.
  final bool highlighted;
}

/// Key/value stats in a bordered card, [columns] per line with hairlines
/// between cells (design handoff S3 "Stats grid").
class BirikimStatGrid extends StatelessWidget {
  const BirikimStatGrid({super.key, required this.stats, this.columns = 2});

  final List<BirikimStat> stats;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final side = BorderSide(color: c.divider);

    return BirikimCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, box) {
          // Large text or a narrow screen: one stat per line, so neither
          // a label nor a figure breaks.
          final columns = _fits(context, box.maxWidth / this.columns) ? this.columns : 1;
          final lines = (stats.length / columns).ceil();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var line = 0; line < lines; line++)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var col = 0; col < columns; col++)
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border(
                                right: col < columns - 1 ? side : BorderSide.none,
                                bottom: line < lines - 1 ? side : BorderSide.none,
                              ),
                            ),
                            child: line * columns + col < stats.length
                                ? _StatCell(stats[line * columns + col])
                                : null,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Whether every label word and every figure fits a cell [width] wide.
  bool _fits(BuildContext context, double width) {
    if (isLargeText(context)) return false;
    final c = context.colors;
    // Less the hairline between cells and the card's border.
    final room = width - _statPad.horizontal - 2;
    final scaler = MediaQuery.textScalerOf(context);
    bool fits(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final ok = painter.width <= room;
      painter.dispose();
      return ok;
    }

    return stats.every(
      (s) =>
          s.label.split(' ').every((w) => fits(w, ui(12, FontWeight.w500, c.inkMuted))) &&
          fits(s.value, ui(15, FontWeight.w600, c.ink)),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell(this.stat);

  final BirikimStat stat;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Label, value and note are read as one stop.
    return MergeSemantics(
      child: ColoredBox(
        color: stat.highlighted ? c.surfaceHighlight : Colors.transparent,
        child: Padding(
          padding: _statPad,
          child: Column(
            spacing: 4,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(stat.label, style: ui(12, FontWeight.w500, c.inkMuted)),
              Text(
                stat.value,
                style: ui(15, FontWeight.w600, stat.valueColor ?? c.ink),
                semanticsLabel: stat.valueSemantics ?? unknownSemantics(stat.value),
              ),
              if (stat.note != null)
                Text(
                  stat.note!,
                  style: ui(11, FontWeight.w400, c.inkFaint, height: 1.3),
                  semanticsLabel: unknownSemantics(stat.note!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pressed rows tint `surfaceHighlight` (the prototype's hover colour); no
/// ripple. Static rows skip the ink layer entirely. Tappable rows are
/// buttons to screen readers, with [tapHint] as the action's name; [label]
/// replaces the row's own text.
class _RowTap extends StatelessWidget {
  const _RowTap({
    required this.onTap,
    required this.child,
    this.tapHint,
    this.label,
    this.selected,
  });

  final VoidCallback? onTap;
  final Widget child;
  final String? tapHint;
  final String? label;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final content = label == null
        ? child
        : Semantics(label: label, excludeSemantics: true, child: child);
    // Each row is its own node: otherwise a lone row, or a static row's
    // text, is merged into the enclosing node and read before the heading
    // above it.
    if (onTap == null) return Semantics(container: true, child: content);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: selected != null ? true : null,
      onTap: onTap,
      onTapHint: tapHint,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          // The Semantics above carries the tap, with its hint.
          excludeFromSemantics: true,
          highlightColor: context.colors.surfaceHighlight,
          splashFactory: NoSplash.splashFactory,
          child: content,
        ),
      ),
    );
  }
}

/// What a screen reader says for a figure: "hesaplanamadı" for the "—"
/// shown when it can't be computed, otherwise the text itself (null).
String? unknownSemantics(String value) => value == '—' ? 'hesaplanamadı' : null;

// Layout values from the prototype that have no token of their own.
const _lineGap = 3.0;
const _badgePad = EdgeInsets.symmetric(horizontal: 8, vertical: 3);
const _legendPadY = 9.0;
const _swatch = 10.0, _swatchRadius = 3.0, _shareWidth = 52.0;
const _statPad = EdgeInsets.symmetric(vertical: 12, horizontal: 14);
