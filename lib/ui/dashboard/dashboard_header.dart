import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../shared/birikim_segmented.dart';
import '../shared/birikim_toast.dart';
import '../shared/hit_slop.dart';
import '../shared/portfolio_view_model.dart' as pvm;
import '../shared/preferences_view_model.dart';
import '../shared/status_chip.dart';

/// S2 header row: the "Birikim" wordmark, the ↻ refresh button and the
/// "Ayarlar" pill (design handoff S2 item 1).
class DashboardHeader extends StatelessWidget {
  const DashboardHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The 40 dp pills take taps 4 dp above and below (48 dp): the slop
    // reaches into the space above the row and the gap under the header.
    return HitSlop(
      margin: const EdgeInsets.only(bottom: _pillSlop),
      child: Padding(
        padding: const EdgeInsets.only(top: _headerTop),
        child: HitSlop(
          margin: const EdgeInsets.only(top: _pillSlop),
          child: Row(
            spacing: BirikimSpace.fieldGap,
            children: [
              // Its own node, so the wordmark isn't merged into the status chip below.
              Expanded(
                child: Semantics(
                  container: true,
                  // The wordmark shrinks rather than breaking with large text.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('Birikim', style: display(28, c.ink, height: 1, ls: -0.01)),
                  ),
                ),
              ),
              _OutlinedPill(
                label: 'Fiyatları yenile',
                onTap: () => refreshPricesWithFeedback(context),
                child: const _RefreshGlyph(),
              ),
              _OutlinedPill(
                label: 'Ayarlar',
                onTap: () => Navigator.pushNamed(context, Routes.settings),
                padding: const EdgeInsets.symmetric(horizontal: _pillPadX),
                child: Text('Ayarlar', style: ui(13, FontWeight.w600, c.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ↻ and pull to refresh (US-2.5): refreshes the prices, then confirms with
/// a light haptic and a toast. Refreshes started elsewhere (app start,
/// reconnect) stay quiet, and a second tap during a refresh adds no second
/// toast.
Future<void> refreshPricesWithFeedback(BuildContext context) async {
  final refresh = context.read<pvm.PortfolioViewModel>().refreshPrices();
  if (_feedbackPending) {
    await refresh;
    return;
  }
  _feedbackPending = true;
  final pvm.RefreshOutcome outcome;
  try {
    outcome = await refresh;
  } finally {
    _feedbackPending = false;
  }
  if (!context.mounted) return;
  switch (outcome) {
    case pvm.RefreshOutcome.updated:
      HapticFeedback.lightImpact();
      showBirikimToast(context, 'Fiyatlar güncellendi.');
    case pvm.RefreshOutcome.failed:
      final hasLast = context.read<pvm.PortfolioViewModel>().hasPrices;
      showBirikimToast(
        context,
        hasLast ? 'Güncel fiyatlar alınamadı. Son fiyatlar kullanılıyor.' : 'Fiyatlar alınamadı.',
        success: false,
      );
    case pvm.RefreshOutcome.offline:
      showBirikimToast(context, 'Çevrimdışısınız — kayıtlı fiyatlar gösteriliyor.', success: false);
  }
}

bool _feedbackPending = false;

/// The "↻" glyph, turning once per 900 ms while prices refresh. When the
/// refresh ends it finishes its turn instead of snapping back.
class _RefreshGlyph extends StatefulWidget {
  const _RefreshGlyph();

  @override
  State<_RefreshGlyph> createState() => _RefreshGlyphState();
}

class _RefreshGlyphState extends State<_RefreshGlyph> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: BirikimMotion.refreshSpin);
  bool _spinning = false;

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spin =
        context.select<pvm.PortfolioViewModel, bool>((vm) => vm.refreshing) &&
        !MediaQuery.disableAnimationsOf(context);
    if (spin != _spinning) {
      _spinning = spin;
      spin ? _turn.repeat() : _turn.forward();
    }
    return RotationTransition(
      turns: _turn,
      child: Text('↻', style: ui(18, FontWeight.w500, context.colors.ink, height: 1)),
    );
  }
}

/// The status chip for the current price snapshot (US-2.4). Hidden until a
/// first snapshot exists, so a cold start never shows a 1970 timestamp; a
/// first refresh that priced nothing still shows what failed.
class PriceStatusChip extends StatelessWidget {
  const PriceStatusChip({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<pvm.PortfolioViewModel>();
    final at = vm.priceSnapshot.asOf;
    final status = vm.status;
    final failed = vm.failedHoldingCount;
    if (status != pvm.PriceStatus.refreshing && !vm.hasPrices && failed == 0) {
      return const SizedBox.shrink();
    }
    // Its own node: left loose, the chip became the label of the header's
    // node and was read before the wordmark.
    return Semantics(container: true, child: _chip(status, at, failed));
  }

  static Widget _chip(pvm.PriceStatus status, DateTime at, int failed) {
    return switch (status) {
      pvm.PriceStatus.refreshing => const StatusChip.refreshing(),
      pvm.PriceStatus.offline => StatusChip.offline(pricesAt: at),
      pvm.PriceStatus.stale => StatusChip.stale(pricesAt: at),
      // Failures of instruments the user doesn't hold don't concern them.
      pvm.PriceStatus.partialFailure when failed > 0 => StatusChip.failed(
        pricesAt: at,
        failedCount: failed,
      ),
      pvm.PriceStatus.partialFailure || pvm.PriceStatus.live => StatusChip.live(pricesAt: at),
    };
  }
}

/// "₺ Lira | $ Dolar | Gram altın" (US-2.2). The choice is persisted by
/// [PreferencesViewModel] and re-expresses every figure on the dashboard.
class UnitSwitcher extends StatelessWidget {
  const UnitSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesViewModel>();
    return BirikimSegmented<DisplayUnit>(
      segments: [for (final u in DisplayUnit.values) BirikimSegment(u, u.label)],
      selected: prefs.unit,
      onChanged: prefs.setUnit,
    );
  }
}

/// A 40 dp outlined control on `surface` (the ↻ circle and the "Ayarlar" pill).
class _OutlinedPill extends StatelessWidget {
  const _OutlinedPill({
    required this.label,
    required this.onTap,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return HitSlop(
      minSize: const Size.square(kMinInteractiveDimension),
      child: Semantics(
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            height: BirikimSize.iconButton,
            constraints: const BoxConstraints(minWidth: BirikimSize.iconButton),
            padding: padding,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.surface,
              border: Border.all(color: c.borderInput),
              borderRadius: BorderRadius.circular(BirikimSize.iconButton / 2),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// Prototype header values without a token of their own.
const _headerTop = 6.0;

/// How far the pills' hit area reaches past their drawn height.
const _pillSlop = (kMinInteractiveDimension - BirikimSize.iconButton) / 2;
const _pillPadX = 14.0;
