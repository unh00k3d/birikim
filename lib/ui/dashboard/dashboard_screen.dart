import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/birikim_theme.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import 'allocation_section.dart';
import 'dashboard_header.dart';
import 'gain_card.dart';
import 'holdings_section.dart';
import 'total_hero.dart';

/// S2 — Dashboard (root). One scrolling column with an 18 dp gap; every
/// number comes from [PortfolioViewModel] and is shown in the unit chosen in
/// [PreferencesViewModel].
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final unit = context.watch<PreferencesViewModel>().unit;
    final s = vm.summary;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            BirikimSpace.screenX,
            _top,
            BirikimSpace.screenX,
            _bottom,
          ),
          children: _gapped([
            const DashboardHeader(),
            const PriceStatusChip(),
            const UnitSwitcher(),
            if (s != null) ...[
              TotalHero(value: vm.toUnit(s.totalValue, unit), unit: unit),
              GainCard(summary: s, unit: unit, convert: vm.toUnit, tufe: vm.tufe),
              AllocationSection(slices: s.allocationSlices, unit: unit, convert: vm.toUnit),
              HoldingsSection(unit: unit),
              const _FooterCaption(),
            ],
          ]),
        ),
      ),
    );
  }
}

class _FooterCaption extends StatelessWidget {
  const _FooterCaption();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: _captionTop),
    child: Text(
      'Aşağı çekin veya ↻ ile fiyatları yenileyin · Yatırım tavsiyesi değildir',
      textAlign: TextAlign.center,
      style: ui(12, FontWeight.w400, context.colors.inkFaint, height: 1.4),
    ),
  );
}

/// Puts the S2 stack gap between [children].
List<Widget> _gapped(List<Widget> children) => [
  for (var i = 0; i < children.length; i++) ...[
    if (i > 0) const SizedBox(height: BirikimSpace.stack),
    children[i],
  ],
];

// Prototype scroll padding: 8 above the header, 150 below so the last row
// clears the FAB.
const _top = 8.0;
const _bottom = 150.0;
const _captionTop = 6.0;
