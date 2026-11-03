import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routing/routes.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../shared/placeholder_screen.dart';
import '../shared/portfolio_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';

/// S3 — Holding detail (market and deposit variants).
class HoldingDetailScreen extends StatelessWidget {
  const HoldingDetailScreen({super.key, required this.holdingId});

  final String holdingId;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final h = vm.holdingById(holdingId);
    if (h == null) return const Scaffold(body: SizedBox()); // deleted
    // TODO(EPIC 3): build S3 from the design. HoldingResult has quantity,
    // average cost, value, unrealised/realised; PortfolioCalculator.realGain
    // gives the real gain; deposit extras are on HoldingResult.deposit.
    return PlaceholderScreen(
      title: 'S3 · ${h.displayName}',
      stories: const ['US-3.1 … US-3.7 (EPIC 3)'],
      screenshots: const [
        '05-S3-detail-ceyrek.png',
        '06-S3-detail-usd.png',
        '07-S3-detail-deposit.png',
      ],
      children: [
        if (h is MarketHolding)
          FilledButton(
            onPressed: () => Navigator.pushNamed(
              context,
              Routes.transaction,
              arguments: TransactionFormArgs(instrumentId: h.instrumentId, holdingId: h.id),
            ),
            child: const Text('Alış ekle'),
          ),
        if (h is MarketHolding)
          OutlinedButton(
            onPressed: () => Navigator.pushNamed(
              context,
              Routes.transaction,
              arguments: TransactionFormArgs(
                instrumentId: h.instrumentId,
                holdingId: h.id,
                side: TxSide.sell,
              ),
            ),
            child: const Text('Satış ekle'),
          ),
        if (h is DepositHolding)
          OutlinedButton(
            onPressed: () => Navigator.pushNamed(context, Routes.depositForm, arguments: h),
            child: const Text('Mevduat koşullarını düzenle'),
          ),
      ],
    );
  }
}
