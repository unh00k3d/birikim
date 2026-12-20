import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/tufe_series.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_card.dart';
import '../shared/gain_text.dart';
import '../shared/text_scale.dart';

/// Nominal and real (after TÜFE) return side by side, a comparison bar and
/// one sentence on the gap (US-2.3). The real cell is tinted on purpose: it
/// is the product's point. When the real return can't be computed it reads
/// "Hesaplanamıyor" with the reason and the footer is hidden.
class GainCard extends StatelessWidget {
  const GainCard({
    super.key,
    required this.summary,
    required this.unit,
    required this.convert,
    required this.tufe,
  });

  final PortfolioSummary summary;
  final DisplayUnit unit;

  /// ₺ → [unit] at today's rates (`PortfolioViewModel.toUnit`).
  final double? Function(double? valueTry, DisplayUnit unit) convert;
  final TufeSeries tufe;

  String _money(double? v) => f.money(convert(v, unit), unit);
  String _signed(double? v) => f.signedMoney(convert(v, unit), unit);

  /// Whether [v] (₺) reads as a loss in [unit], rounded to kuruş as the
  /// figures above show it.
  bool _isLoss(double v) => f.roundHalfUp(convert(v, unit) ?? v, 2) < 0;

  /// The sentence under the comparison bar, following the figures' signs:
  /// a nominal loss, a nominal gain that inflation turned into a loss, or
  /// how much of the gain inflation ate. Null when inflation ate nothing
  /// that shows (e.g. no TÜFE month after the purchases yet).
  String? _gapSentence(double realGain) {
    final s = summary;
    if (_isLoss(s.nominalGain) && _isLoss(realGain)) {
      return 'Nominal olarak da zarardasınız; enflasyondan sonra alım gücünüz '
          '${_money(-realGain)} azaldı.';
    }
    if (_isLoss(realGain)) {
      return 'Nominal olarak kârdasınız, ama enflasyondan sonra alım gücünüz '
          '${_money(-realGain)} azaldı.';
    }
    final erosion = s.inflationErosion ?? 0;
    if (f.roundHalfUp(convert(erosion, unit) ?? erosion, 2) == 0) return null;
    return 'Enflasyon, nominal kazancınızın ${_money(erosion)} '
        'kadarını eritti. TÜFE: ${f.monthName(tufe.latestMonth!)}.';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = summary;
    final realGain = s.realGain;
    final gap = realGain == null ? null : _gapSentence(realGain);

    final nominal = _Cell(
      label: 'Nominal getiri',
      children: [
        // Net invested ≤ 0 has no meaningful %: the amount takes its place.
        if (s.nominalPct != null) ...[
          GainText(
            percent: s.nominalPct,
            signOf: convert(s.nominalGain, unit),
            size: _pctSize,
            height: 1,
          ),
          _Amount(_signed(s.nominalGain)),
        ] else ...[
          GainText(amount: convert(s.nominalGain, unit), unit: unit, size: _pctSize, height: 1),
          const _Amount('Net yatırım ≤ 0'),
        ],
      ],
    );

    final real = _Cell(
      label: 'Reel getiri · TÜFE sonrası',
      color: c.surfaceHighlight,
      children: [
        if (realGain == null)
          GainUnavailable(reason: realUnavailableReason(tufe))
        else if (s.realPct != null) ...[
          GainText(percent: s.realPct, signOf: convert(realGain, unit), size: _pctSize, height: 1),
          _Amount(_signed(realGain)),
        ] else
          GainText(amount: convert(realGain, unit), unit: unit, size: _pctSize, height: 1),
      ],
    );

    return BirikimCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Large text: one return under the other, so the figures don't break.
          if (isLargeText(context))
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.border)),
              ),
              child: nominal,
            ),
          if (isLargeText(context))
            real
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: c.border)),
                      ),
                      child: nominal,
                    ),
                  ),
                  Expanded(child: real),
                ],
              ),
            ),
          if (realGain != null)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: BirikimSpace.fieldGap,
                  horizontal: BirikimSpace.cardPad,
                ),
                child: Column(
                  spacing: 8,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Decorative: the figures above and the sentence below say it.
                    ExcludeSemantics(
                      child: _ComparisonBar(nominal: s.gainBar.nominal, real: s.gainBar.real),
                    ),
                    ?gap == null
                        ? null
                        : Text(gap, style: ui(13, FontWeight.w500, c.inkSecondary, height: 1.4)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.label, required this.children, this.color});

  final String label;
  final List<Widget> children;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    color: color,
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: BirikimSpace.cardPad),
    child: Column(
      spacing: BirikimSpace.labelGap,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ui(12, FontWeight.w500, context.colors.inkMuted)),
        ...children,
      ],
    ),
  );
}

/// The amount under a percentage (13/500 `inkMuted`).
class _Amount extends StatelessWidget {
  const _Amount(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: ui(13, FontWeight.w500, context.colors.inkMuted));
}

/// 8 dp bar on `track`: nominal in `goldSoft`, real in `gold` on top.
class _ComparisonBar extends StatelessWidget {
  const _ComparisonBar({required this.nominal, required this.real});

  final double nominal, real;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget fill(double w, Color color) => FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: w,
      heightFactor: 1,
      child: ColoredBox(color: color),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(_barHeight / 2),
      child: SizedBox(
        height: _barHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: c.track),
            fill(nominal, c.goldSoft),
            fill(real, c.gold),
          ],
        ),
      ),
    );
  }
}

// Prototype gain card values without a token of their own.
const _pctSize = 22.0;
const _barHeight = 8.0;
