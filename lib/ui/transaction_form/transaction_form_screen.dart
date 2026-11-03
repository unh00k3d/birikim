import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../shared/placeholder_screen.dart';
import 'transaction_form_view_model.dart';

/// S5 — Add / edit transaction.
class TransactionFormScreen extends StatelessWidget {
  const TransactionFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TransactionFormViewModel>();
    // TODO(EPIC 5): build S5 from the design. The ViewModel handles price
    // prefill, Turkish number parsing, live summary, every validation rule
    // and saving (offline-safe).
    return PlaceholderScreen(
      title: 'S5 · ${vm.isEditing ? 'İşlemi düzenle' : vm.instrument.name}',
      stories: const ['US-5.1 … US-5.6 (EPIC 5)'],
      screenshots: const [
        '12-S5-buy.png',
        '13-S5-sell.png',
        '37-state-oversell-error.png',
        '32-state-offline-pending-tx.png',
      ],
    );
  }
}
