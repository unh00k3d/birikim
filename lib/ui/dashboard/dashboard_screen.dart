import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../shared/placeholder_screen.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';

/// S2 — Dashboard (root).
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final unit = context.watch<PreferencesViewModel>().unit;
    final s = vm.summary;
    // TODO(EPIC 2): build S2 from the design — header, status chip, unit
    // switcher, hero, gain card, value chart, allocation, holdings, FAB,
    // empty state. All numbers are already available on PortfolioViewModel.
    return PlaceholderScreen(
      title: 'S2 · Dashboard',
      showBack: false,
      stories: const ['US-2.1 … US-2.10 (EPIC 2)'],
      screenshots: const ['04-S2-dashboard.png', '30-state-empty.png', '31…36 states'],
      children: [
        Text('Durum: ${vm.status.name} · holdings: ${vm.holdings.length}'),
        if (s != null) ...[
          Text('Toplam: ${f.money(vm.toUnit(s.totalValue, unit), unit)}'),
          Text('Nominal: ${f.pct(s.nominalPct)} · Reel: ${f.pct(s.realPct)}'),
        ],
        for (final h in vm.holdings)
          ListTile(
            title: Text(h.displayName),
            subtitle: Text(f.money(vm.toUnit(vm.results[h.id]?.value, unit), unit)),
            onTap: () => Navigator.pushNamed(context, Routes.holding, arguments: h.id),
          ),
        FilledButton(
          onPressed: () => Navigator.pushNamed(context, Routes.addHolding),
          child: const Text('+ Varlık ekle'),
        ),
        TextButton(
          onPressed: () => Navigator.pushNamed(context, Routes.settings),
          child: const Text('Ayarlar'),
        ),
        TextButton(onPressed: vm.refreshPrices, child: const Text('↻ Fiyatları yenile')),
      ],
    );
  }
}
