import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/chart_range.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/services/value_series.dart';
import '../shared/birikim_card.dart';
import '../shared/chart_parts.dart';
import '../shared/hit_slop.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import '../shared/text_scale.dart';

/// "Zaman içinde değer" (US-2.6): the portfolio's value by day with the net
/// invested as a dashed line, a Nominal | Reel toggle and the range buttons.
/// Range and mode persist. Hidden until there are two days to draw (no
/// zero-filled charts).
class ValueChartCard extends StatelessWidget {
  const ValueChartCard({super.key, required this.unit});

  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesViewModel>();
    final range = ChartRange.fromCode(prefs.chartRange);
    final series = context.watch<PortfolioViewModel>().valueSeries(
      range,
      unit,
      real: prefs.chartReal,
    );
    if (!series.canDraw) return const SizedBox.shrink();

    final c = context.colors;
    final caption = ui(11, FontWeight.w500, c.inkFaint);
    return BirikimCard(
      // The range buttons take taps in the bottom padding (8 of the 16 dp),
      // the mode toggle in the top padding.
      padding: const EdgeInsets.fromLTRB(
        BirikimSpace.cardPad,
        BirikimSpace.cardPad,
        BirikimSpace.cardPad,
        BirikimSpace.cardPad - ChartRangeBar.slop,
      ),
      child: HitSlop(
        margin: const EdgeInsets.only(top: BirikimSpace.cardPad, bottom: ChartRangeBar.slop),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TitleRow(real: prefs.chartReal, onReal: prefs.setChartReal),
            const SizedBox(height: _gap),
            const _Legend(),
            const SizedBox(height: _gap),
            _Chart(series: series, unit: unit),
            const SizedBox(height: _gap),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(f.date(series.startDay!), style: caption),
                Text('Bugün', style: caption),
              ],
            ),
            const SizedBox(height: _gap - ChartRangeBar.slop),
            ChartRangeBar(selected: range, onChanged: (r) => prefs.setChartRange(r.code)),
            if (series.realUnavailable) ...[
              const SizedBox(height: _gap - ChartRangeBar.slop),
              Text(
                'Reel grafik için enflasyon verisi eksik; nominal gösteriliyor.',
                style: ui(12, FontWeight.w400, c.inkFaint, height: 1.35),
              ),
              const SizedBox(height: ChartRangeBar.slop),
            ],
          ],
        ),
      ),
    );
  }
}

/// Gap between the card's rows (prototype `gap: 12px`).
const _gap = 12.0;

class _TitleRow extends StatelessWidget {
  const _TitleRow({required this.real, required this.onReal});

  final bool real;
  final ValueChanged<bool> onReal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget mode(String label, bool value, EdgeInsets margin) => ChartToggleButton(
      label: label,
      selected: real == value,
      height: 26,
      radius: 6,
      fill: c.ink,
      foreground: c.onInk,
      idleForeground: c.inkMuted,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      // The track's 2 dp padding takes taps for the nearest button.
      margin: margin,
      onTap: () => onReal(value),
    );
    final title = Semantics(
      header: true,
      container: true,
      child: Text('Zaman içinde değer', style: ui(15, FontWeight.w600, c.ink)),
    );
    final toggle = DecoratedBox(
      decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mode('Nominal', false, const EdgeInsets.fromLTRB(2, 2, 1, 2)),
          mode('Reel', true, const EdgeInsets.fromLTRB(1, 2, 2, 2)),
        ],
      ),
    );
    // The 30 dp toggle takes taps over 48 dp, into the gap below and the
    // card padding above (or the gap under the title).
    const slop = EdgeInsets.symmetric(vertical: 9);
    // Large text: the toggle goes under the title, which would otherwise
    // break over three lines beside it.
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          title,
          HitSlop(margin: slop, child: toggle),
        ],
      );
    }
    return HitSlop(
      margin: slop,
      child: Row(
        children: [
          Expanded(child: title),
          toggle,
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = ui(12, FontWeight.w500, c.inkMuted);
    Widget item(Widget swatch, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 6),
        Text(label, style: style),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          item(SizedBox(width: 14, height: 2, child: ColoredBox(color: c.gold)), 'Değer'),
          item(
            CustomPaint(size: const Size(14, 2), painter: _DashPainter(c.inkFaint)),
            'Net yatırılan',
          ),
        ],
      ),
    );
  }
}

/// The legend's 14 dp dashed swatch (2 px, dash 4/4 as the line).
class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = size.height;
    for (var x = 0.0; x < size.width; x += 8) {
      final end = x + 4 < size.width ? x + 4 : size.width;
      canvas.drawLine(Offset(x, size.height / 2), Offset(end, size.height / 2), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _Chart extends StatelessWidget {
  const _Chart({required this.series, required this.unit});

  final ValueSeries series;
  final DisplayUnit unit;

  static const _height = 150.0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final points = series.points;
    final start = points.first.day;
    double x(DateTime d) => d.difference(start).inDays.toDouble();
    final values = [for (final p in points) FlSpot(x(p.day), p.value)];
    final nets = [for (final p in points) FlSpot(x(p.day), p.netInvested)];
    final scale = ChartScale.of([
      for (final p in points) ...[p.value, p.netInvested],
    ], height: _height);
    final last = points.last;

    return Semantics(
      container: true,
      label:
          'Değer başlangıçta ${f.money(points.first.value, unit)}, '
          'bugün ${f.money(last.value, unit)}. '
          'Net yatırılan bugün ${f.money(last.netInvested, unit)}.',
      excludeSemantics: true,
      child: SizedBox(
        height: _height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ChartCrossfade(
                data: Object.hashAll([
                  unit,
                  for (final p in points) ...[p.day, p.value, p.netInvested],
                ]),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: LineChart(
                        duration: Duration.zero,
                        LineChartData(
                          minX: 0,
                          maxX: values.last.x,
                          minY: scale.minY,
                          maxY: scale.maxY,
                          lineTouchData: const LineTouchData(enabled: false),
                          gridData: const FlGridData(show: false),
                          titlesData: const FlTitlesData(show: false),
                          borderData: FlBorderData(show: false),
                          clipData: const FlClipData.none(),
                          extraLinesData: ExtraLinesData(
                            extraLinesOnTop: false,
                            horizontalLines: [
                              for (final y in [scale.high, scale.low])
                                HorizontalLine(y: y, color: c.divider, strokeWidth: 1),
                            ],
                          ),
                          lineBarsData: [
                            LineChartBarData(
                              spots: nets,
                              color: c.inkFaint,
                              barWidth: 1.5,
                              dashArray: const [4, 4],
                              dotData: const FlDotData(show: false),
                            ),
                            LineChartBarData(
                              spots: values,
                              color: c.gold,
                              barWidth: 2.2,
                              isStrokeJoinRound: true,
                              belowBarData: BarAreaData(
                                show: true,
                                color: c.gold.withValues(alpha: 0.1),
                              ),
                              // Drawn by ChartEndDot, so it glides instead of fading.
                              dotData: const FlDotData(show: false),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ChartEdgeLabel(f.wholeMoney(scale.high, unit), top: true),
                    ChartEdgeLabel(f.wholeMoney(scale.low, unit), top: false),
                  ],
                ),
              ),
            ),
            ChartEndDot(top: scale.offsetOf(last.value, _height)),
          ],
        ),
      ),
    );
  }
}
