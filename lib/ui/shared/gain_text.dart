import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/tufe_series.dart';

/// Label shown in place of a gain that cannot be computed (handoff S2/S3).
const unavailableLabel = 'Hesaplanamıyor';

/// Why a real (after TÜFE) figure is unavailable: a cash flow predates the
/// [tufe] series (spec §8.3), or the series hasn't loaded. Shown under
/// "Hesaplanamıyor" on the S2 gain card and the S3 "Reel getiri" cell.
String realUnavailableReason(TufeSeries tufe) {
  final first = tufe.firstMonth;
  if (first == null) return 'Enflasyon verisi henüz yüklenmedi.';
  return 'Enflasyon verisi ${f.monthName(first)} itibarıyla mevcut; '
      'daha eski alımlarınız hesaplanamıyor.';
}

/// A signed gain in the gain colour: positive (also zero) or negative, from
/// [BirikimColors.gain]. Shows the amount, the percent or both:
///
/// - amount only: `+148.659,38 ₺`
/// - percent only: `+30,7 %`
/// - both: `+148.659,38 ₺ (+30,7 %)`
///
/// The colour follows [amount] (or [signOf]) when given, otherwise [percent]. When both are
/// null the gain is unknown: the text reads "Hesaplanamıyor" in `inkFaint`.
/// Values come from the calculator; this widget only formats and colours them.
class GainText extends StatelessWidget {
  const GainText({
    super.key,
    this.amount,
    this.percent,
    this.unit = DisplayUnit.tryLira,
    this.prefix,
    this.size = 13,
    this.weight = FontWeight.w600,
    this.height,
    this.textAlign,
    this.signOf,
  });

  /// Gain amount, already in [unit].
  final num? amount;

  /// Gain as a fraction: 0.307 is shown as `+30,7 %`.
  final num? percent;
  final DisplayUnit unit;

  /// Text before the figures in the same colour, e.g. "Gerçekleşmemiş ".
  final String? prefix;

  /// 13/600 in holding rows, 14/600 on the detail header, 22/600 on the gain card.
  final double size;
  final FontWeight weight;

  /// Line height; 1 on the gain card (`type.gainPct`).
  final double? height;
  final TextAlign? textAlign;

  /// The amount a percent-only gain belongs to, shown elsewhere (the gain
  /// card prints it on the next line). It colours the percent and signs a
  /// `0,0 %`, so a tiny loss never reads as a green `+0,0 %`.
  final num? signOf;

  bool get _known => amount != null || percent != null;

  /// The formatted text, without [prefix].
  String get value {
    if (!_known) return unavailableLabel;
    final a = amount == null ? null : f.signedMoney(amount, unit);
    final p = percent == null ? null : f.pct(percent, signOf: amount ?? signOf);
    if (a != null && p != null) return '$a ($p)';
    return a ?? p!;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text(
      '${prefix ?? ''}$value',
      style: ui(size, weight, switch (amount ?? signOf) {
        final a? => c.gain(a),
        null => c.gain(percent, decimals: 3),
      }, height: height),
      textAlign: textAlign,
    );
  }
}

/// The gain card cell when a gain cannot be computed: "Hesaplanamıyor"
/// (16/600, `inkFaint`) and the [reason] below it (12/1.35, `inkMuted`).
/// Never show a nominal figure in its place (handoff S2 "Real unavailable").
class GainUnavailable extends StatelessWidget {
  const GainUnavailable({super.key, this.reason});

  /// Why it cannot be computed, e.g. "Enflasyon verisi Ocak 2025 itibarıyla mevcut".
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(unavailableLabel, style: ui(16, FontWeight.w600, c.inkFaint, height: 1.1)),
        if (reason != null) Text(reason!, style: ui(12, FontWeight.w400, c.inkMuted, height: 1.35)),
      ],
    );
  }
}
