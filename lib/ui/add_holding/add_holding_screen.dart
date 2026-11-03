import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/routes.dart';
import '../../domain/models/asset_type.dart';
import '../shared/placeholder_screen.dart';
import '../shared/portfolio_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';
import 'add_holding_view_model.dart';

/// S4 — Add holding: choose type, then instrument.
class AddHoldingScreen extends StatelessWidget {
  const AddHoldingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AddHoldingViewModel>();
    final portfolio = context.read<PortfolioViewModel>();
    // TODO(EPIC 4): build S4 from the design (type cards, instrument list with
    // live price and "Portföyde" chip, crypto search).
    return PlaceholderScreen(
      title: 'S4 · Varlık ekle ${vm.step} / 2',
      stories: const ['US-4.1 … US-4.4 (EPIC 4)'],
      screenshots: const [
        '08-S4-add-type.png',
        '09-S4-add-gold.png',
        '10-S4-add-crypto.png',
        '11-S4-deposit-form.png',
      ],
      children: [
        if (vm.step == 1)
          for (final t in AssetType.values)
            ListTile(
              title: Text(t.label),
              subtitle: Text(t.description),
              onTap: () => switch (t) {
                AssetType.deposit => Navigator.pushReplacementNamed(context, Routes.depositForm),
                AssetType.cash => Navigator.pushReplacementNamed(
                  context,
                  Routes.transaction,
                  arguments: TransactionFormArgs(
                    instrumentId: 'TRY',
                    holdingId: portfolio.holdingForInstrument('TRY')?.id,
                  ),
                ),
                _ => vm.pickType(t),
              },
            )
        else
          for (final i in vm.options)
            ListTile(
              title: Text(i.name),
              subtitle: Text(portfolio.holdingForInstrument(i.id) != null ? 'Portföyde' : i.unit),
              onTap: () => Navigator.pushReplacementNamed(
                context,
                Routes.transaction,
                arguments: TransactionFormArgs(
                  instrumentId: i.id,
                  holdingId: portfolio.holdingForInstrument(i.id)?.id,
                ),
              ),
            ),
      ],
    );
  }
}
