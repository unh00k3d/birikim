import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/chart_range.dart';
import '../shared/birikim_toast.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import '../shared/refresh_pulse.dart';
import 'allocation_section.dart';
import 'dashboard_header.dart';
import 'empty_dashboard.dart';
import 'gain_card.dart';
import 'holdings_section.dart';
import 'total_hero.dart';
import 'value_chart_card.dart';

/// S2 — Dashboard (root). One scrolling column with an 18 dp gap; every
/// number comes from [PortfolioViewModel] and is shown in the unit chosen in
/// [PreferencesViewModel].
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final prefs = context.watch<PreferencesViewModel>();
    final unit = prefs.unit;
    final s = vm.summary;

    final hasHoldings = s != null;

    return _SyncToasts(
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              RefreshPulse(
                active: vm.refreshing,
                child: RefreshIndicator(
                  onRefresh: () => _pullToRefresh(context),
                  color: context.colors.gold,
                  backgroundColor: context.colors.surface,
                  child: ListView(
                    // Short content (the empty state) can be pulled too.
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      BirikimSpace.screenX,
                      _top,
                      BirikimSpace.screenX,
                      hasHoldings ? _bottomWithFab : _bottom,
                    ),
                    children: [
                      // One list item, so the header pills and the unit
                      // switcher can take taps in the gaps around them (48 dp
                      // hit areas); a list item only takes taps inside its
                      // own bounds.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ..._gapped(const [DashboardHeader(), PriceStatusChip(), UnitSwitcher()]),
                          if (vm.isEmpty || s != null) const SizedBox(height: BirikimSpace.stack),
                        ],
                      ),
                      ..._gapped([
                        if (vm.isEmpty) const EmptyDashboard(),
                        if (s != null) ...[
                          TotalHero(value: vm.toUnit(s.totalValue, unit), unit: unit),
                          GainCard(summary: s, unit: unit, convert: vm.toUnit, tufe: vm.tufe),
                          // No zero-filled charts: shown from two days on.
                          if (vm
                              .valueSeries(
                                ChartRange.fromCode(prefs.chartRange),
                                unit,
                                real: prefs.chartReal,
                              )
                              .canDraw)
                            ValueChartCard(unit: unit),
                          AllocationSection(
                            slices: s.allocationSlices,
                            unit: unit,
                            convert: vm.toUnit,
                          ),
                          HoldingsSection(unit: unit),
                          const _FooterCaption(),
                        ],
                      ]),
                    ],
                  ),
                ),
              ),
              // The empty state has its own call to action instead.
              if (hasHoldings)
                Positioned(
                  right: BirikimSpace.screenX,
                  bottom: _fabBottom + MediaQuery.paddingOf(context).bottom,
                  child: const AddHoldingFab(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Says so when a save that already showed as done is rejected by the
/// server and rolled back, and when changes saved offline have synced after
/// the connection came back (US-5.5). The dashboard is the root route, so
/// it is mounted under whichever screen is open.
class _SyncToasts extends StatefulWidget {
  const _SyncToasts({required this.child});

  final Widget child;

  @override
  State<_SyncToasts> createState() => _SyncToastsState();
}

class _SyncToastsState extends State<_SyncToasts> {
  final _subs = <StreamSubscription<void>>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cancel();
    final vm = context.read<PortfolioViewModel>();
    _subs.addAll([
      vm.writeFailures.listen((_) {
        if (mounted) {
          showBirikimToast(context, 'Değişiklik kaydedilemedi ve geri alındı.', success: false);
        }
      }),
      vm.pendingSynced.listen((_) {
        if (mounted) {
          showBirikimToast(context, 'Bağlantı geldi — bekleyen işlemler senkronize edildi.');
        }
      }),
      vm.imported.listen((n) {
        if (mounted) {
          showBirikimToast(context, 'Bu cihazdaki ${n0(n)} varlık hesabınıza aktarıldı.');
        }
      }),
    ]);
  }

  void _cancel() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pull to refresh (US-2.5): a tick when the pull arms the refresh, then the
/// same refresh, toast and haptic as ↻.
Future<void> _pullToRefresh(BuildContext context) {
  HapticFeedback.selectionClick();
  return refreshPricesWithFeedback(context);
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
// clears the FAB, which sits 24 above the bottom edge.
const _top = 8.0;
const _bottomWithFab = 150.0;
const _bottom = 24.0;
const _fabBottom = 24.0;
const _captionTop = 6.0;
