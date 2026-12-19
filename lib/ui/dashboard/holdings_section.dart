import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/holding.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/refresh_pulse.dart';
import '../shared/section_header.dart';

/// "Varlıklar" (US-2.8): every holding, grouped by asset type in
/// [AssetType] order. Each group has an overline header with its total and
/// one card of rows; tapping a row opens the holding (S3).
class HoldingsSection extends StatelessWidget {
  const HoldingsSection({super.key, required this.unit});

  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final c = context.colors;
    final allocation = vm.summary?.allocation ?? const {};

    return Column(
      spacing: _groupGap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          container: true,
          child: Text('Varlıklar', style: ui(15, FontWeight.w600, c.ink)),
        ),
        for (final type in AssetType.values)
          if (vm.holdings.any((h) => h.type == type))
            // No wrapper node: the header is its own node, and a wrapper absorbs
            // a single row so TalkBack would read it before its heading.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionHeader(
                  title: type.label,
                  // Priced holdings only, like the total (spec §9).
                  trailing: f.money(vm.toUnit(allocation[type], unit), unit),
                ),
                BirikimRowCard(
                  children: [
                    for (final h in vm.holdings.where((h) => h.type == type))
                      _HoldingRow(holding: h, unit: unit),
                  ],
                ),
              ],
            ),
      ],
    );
  }
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow({required this.holding, required this.unit});

  final Holding holding;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final c = context.colors;
    final h = holding;
    final r = vm.results[h.id];
    final closed = h is MarketHolding && r != null && r.quantity == 0;

    final subtitle = r == null ? null : _subtitle(vm, h, r);
    final note = _note(vm, h);
    final value = f.money(vm.toUnit(r?.value, unit), unit);
    // A closed position has no unrealised gain; its sub-line shows the realised one.
    final gain = closed ? null : f.pct(r?.unrealisedPct, signOf: r?.unrealised);

    return BirikimListRow(
      title: h.displayName,
      subtitle: subtitle,
      note: note,
      value: value,
      valueOpacity: RefreshPulse.of(context),
      secondary: gain,
      secondaryColor: c.gain(r?.unrealised),
      // Bare figures read badly; name them.
      semanticsLabel: [
        h.displayName,
        ?subtitle,
        ?note,
        'değer ${unknownSemantics(value) ?? value}',
        if (gain != null) 'getiri ${unknownSemantics(gain) ?? gain}',
      ].join(', '),
      onTap: () => Navigator.pushNamed(context, Routes.holding, arguments: h.id),
    );
  }

  /// "6 adet · ort. 6.793,33 ₺", "%42,0 · 25 gün kaldı" or "Kalmadı · gerçekleşen +X".
  String _subtitle(PortfolioViewModel vm, Holding h, HoldingResult r) {
    switch (h) {
      case DepositHolding():
        final d = r.deposit;
        if (d == null) return f.rate(h.ratePct); // starts in the future
        return '${f.rate(h.ratePct)} · ${d.matured ? 'Vadesi doldu' : '${d.daysLeft} gün kaldı'}';
      case MarketHolding():
        if (r.quantity == 0) {
          return 'Kalmadı · gerçekleşen ${f.signedMoney(vm.toUnit(r.realised, unit), unit)}';
        }
        final i = h.instrument;
        return '${f.quantity(r.quantity, maxDecimals: i.maxDecimals)} ${i.unit} · '
            'ort. ${f.price(r.averageCost, decimals: i.priceDecimals)}';
    }
  }

  /// Red line for a holding whose live price could not be fetched. A holding
  /// still waiting for its first price is not flagged.
  String? _note(PortfolioViewModel vm, Holding h) {
    if (!vm.priceFailed(h)) return null;
    final at = vm.lastPriceAt(h);
    return at == null ? 'Fiyat alınamadı' : 'Fiyat alınamadı · son fiyat ${f.dateTime(at)}';
  }
}

/// Gap between the "Varlıklar" title and the groups (prototype `gap: 6px`).
const _groupGap = 6.0;
