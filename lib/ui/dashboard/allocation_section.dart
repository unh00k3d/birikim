import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';

/// "Dağılım" (US-2.7): a stacked bar of the asset types and one legend row
/// per type with its amount in the display unit and its share.
class AllocationSection extends StatelessWidget {
  const AllocationSection({
    super.key,
    required this.slices,
    required this.unit,
    required this.convert,
  });

  /// From [PortfolioSummary.allocationSlices].
  final List<AllocationSlice> slices;
  final DisplayUnit unit;

  /// ₺ → [unit] at today's rates (`PortfolioViewModel.toUnit`).
  final double? Function(double? valueTry, DisplayUnit unit) convert;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      spacing: BirikimSpace.fieldGap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          container: true,
          child: Text('Dağılım', style: ui(15, FontWeight.w600, c.ink)),
        ),
        if (slices.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(_barHeight / 2),
            child: SizedBox(
              height: _barHeight,
              child: Row(
                spacing: _barGap,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final s in slices)
                    Expanded(
                      // Flex needs integers: shares in basis points.
                      flex: (s.share * _flexScale).round().clamp(1, _flexScale),
                      child: ColoredBox(color: s.type.color),
                    ),
                ],
              ),
            ),
          ),
        DividedColumn(
          dividerAfterLast: true,
          children: [
            for (final s in slices)
              BirikimLegendRow(
                color: s.type.color,
                label: s.type.shortLabel,
                value: f.money(convert(s.value, unit), unit),
                share: f.share(s.share),
              ),
          ],
        ),
      ],
    );
  }
}

// Prototype allocation bar values without a token of their own.
const _barHeight = 14.0;
const _barGap = 2.0;
const _flexScale = 10000;
