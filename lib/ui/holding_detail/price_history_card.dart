import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/chart_range.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/services/price_series.dart';
import '../shared/birikim_card.dart';
import '../shared/chart_parts.dart';
import '../shared/hit_slop.dart';
import '../shared/text_scale.dart';

/// "Fiyat geçmişi" on S3 (US-3.2): the instrument's daily ₺ unit price with
/// the holding's buys (green) and sells (red) at their date and price, and
/// the same range buttons as S2. The range is this screen's own (1Y at
/// first) and isn't remembered. The caller hides the card when
/// [seriesOf] has nothing to draw.
class PriceHistoryCard extends StatefulWidget {
  const PriceHistoryCard({super.key, required this.holding, required this.seriesOf});

  final MarketHolding holding;

  /// `PortfolioViewModel.priceSeries` for [holding].
  final PriceSeries Function(ChartRange range) seriesOf;

  @override
  State<PriceHistoryCard> createState() => _PriceHistoryCardState();
}

class _PriceHistoryCardState extends State<PriceHistoryCard> {
  var _range = ChartRange.year1;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final series = widget.seriesOf(_range);
    final title = Semantics(
      header: true,
      container: true,
      child: Text('Fiyat geçmişi', style: ui(15, FontWeight.w600, c.ink)),
    );
    final unitNote = Text('birim fiyat, ₺', style: ui(12, FontWeight.w500, c.inkMuted));
    return BirikimCard(
      // The range buttons take taps in the bottom padding (8 of the 16 dp).
      padding: const EdgeInsets.fromLTRB(
        BirikimSpace.cardPad,
        BirikimSpace.cardPad,
        BirikimSpace.cardPad,
        BirikimSpace.cardPad - ChartRangeBar.slop,
      ),
      child: HitSlop(
        margin: const EdgeInsets.only(bottom: ChartRangeBar.slop),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isLargeText(context))
              // Large text: the unit note goes under the title.
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [title, unitNote],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: title),
                  unitNote,
                ],
              ),
            const SizedBox(height: _gap),
            const _Legend(),
            const SizedBox(height: _gap),
            if (series.canDraw)
              _Chart(series: series, priceDecimals: widget.holding.instrument.priceDecimals)
            else
              // A range with fewer than two stored days (e.g. 1A right
              // after the history started): keep the card's height.
              const SizedBox(height: _Chart.height),
            const SizedBox(height: _gap - ChartRangeBar.slop),
            ChartRangeBar(selected: _range, onChanged: (r) => setState(() => _range = r)),
          ],
        ),
      ),
    );
  }
}

/// Gap between the card's rows (prototype `gap: 12px`).
const _gap = 12.0;

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = ui(12, FontWeight.w500, c.inkMuted);
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 9,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: style),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [item(c.positive, 'Alış'), item(c.negative, 'Satış')],
      ),
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({required this.series, required this.priceDecimals});

  final PriceSeries series;
  final int priceDecimals;

  static const height = 130.0;

  /// Edge labels: whole lira from 1.000 ₺ (prototype), else the
  /// instrument's own precision (fund prices keep 6 decimals).
  String _label(double v) =>
      v.abs() >= 1000 ? '${f.n0(v)}${f.nbsp}₺' : f.price(v, decimals: priceDecimals);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final points = series.points;
    final start = points.first.day;
    double x(DateTime d) => d.difference(start).inDays.toDouble();
    final line = [for (final p in points) FlSpot(x(p.day), p.price)];
    // The markers are kept in view too: a trade at a jeweller's price can
    // sit off the market line.
    final scale = ChartScale.of([
      for (final p in points) p.price,
      for (final m in series.markers) m.price,
    ], height: height);

    LineChartBarData markers(TxSide side, Color color) => LineChartBarData(
      spots: [
        for (final m in series.markers)
          if (m.side == side) FlSpot(x(m.day), m.price),
      ],
      color: Colors.transparent,
      barWidth: 0,
      dotData: FlDotData(
        getDotPainter: (_, _, _, _) =>
            FlDotCirclePainter(radius: 5, color: color, strokeWidth: 2, strokeColor: c.surface),
      ),
    );

    final buys = series.markers.where((m) => m.side == TxSide.buy).length;
    final sells = series.markers.length - buys;
    return Semantics(
      container: true,
      label: [
        'Birim fiyat başlangıçta ${f.price(points.first.price, decimals: priceDecimals)}, '
            'bugün ${f.price(points.last.price, decimals: priceDecimals)}.',
        if (buys > 0) '${f.n0(buys)} alış',
        if (sells > 0) '${f.n0(sells)} satış',
      ].join(' '),
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: ChartCrossfade(
          data: Object.hashAll([...points, ...series.markers]),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: LineChart(
                  duration: Duration.zero,
                  LineChartData(
                    minX: 0,
                    maxX: line.last.x,
                    minY: scale.minY,
                    maxY: scale.maxY,
                    lineTouchData: const LineTouchData(enabled: false),
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    clipData: const FlClipData.none(),
                    lineBarsData: [
                      LineChartBarData(
                        spots: line,
                        color: c.ink,
                        barWidth: 1.8,
                        isStrokeJoinRound: true,
                        belowBarData: BarAreaData(show: true, color: c.ink.withValues(alpha: 0.06)),
                        dotData: const FlDotData(show: false),
                      ),
                      if (buys > 0) markers(TxSide.buy, c.positive),
                      if (sells > 0) markers(TxSide.sell, c.negative),
                    ],
                  ),
                ),
              ),
              ChartEdgeLabel(_label(scale.high), top: true),
              ChartEdgeLabel(_label(scale.low), top: false),
            ],
          ),
        ),
      ),
    );
  }
}
