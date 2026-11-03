import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../shared/placeholder_screen.dart';
import 'deposit_form_view_model.dart';

/// S4 deposit form (create / edit a vadeli mevduat).
class DepositFormScreen extends StatelessWidget {
  const DepositFormScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DepositFormViewModel>();
    // TODO(US-4.3, US-3.6): build the deposit form from the design. Validation,
    // live summary (maturity, value at maturity) and saving are in the ViewModel.
    return PlaceholderScreen(
      title: vm.editing == null ? 'Vadeli mevduat' : 'Mevduatı düzenle',
      stories: const ['US-4.3 Add deposit', 'US-3.6 Edit deposit terms'],
      screenshots: const ['11-S4-deposit-form.png', '23-dark-deposit.png'],
    );
  }
}
