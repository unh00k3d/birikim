import 'package:flutter/foundation.dart';

import '../../core/routing/routes.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/instrument.dart';
import '../shared/portfolio_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';

/// Where S4 continues once the user has made a choice: a named route and its
/// arguments, opened with `pushReplacementNamed` (docs/05-architecture.md).
typedef AddHoldingNext = ({String route, Object? arguments});

/// S4 — two steps: pick an asset type, then an instrument.
/// Deposit → deposit form; TL cash → straight to S5 in cash mode.
class AddHoldingViewModel extends ChangeNotifier {
  AddHoldingViewModel({required this.portfolio}) {
    portfolio.addListener(notifyListeners);
  }

  /// Prices and holdings; S4 rebuilds when they change.
  final PortfolioViewModel portfolio;

  AssetType? type;
  String query = '';

  int get step => type == null ? 1 : 2;

  /// Top bar caption: "1 / 2" or "2 / 2".
  String get stepCaption => '$step / 2';

  /// Step 1 tap. Deposit and TL cash have no instrument list, so they return
  /// where to go next; the other types move on to step 2 and return null.
  AddHoldingNext? chooseType(AssetType t) {
    switch (t) {
      case AssetType.deposit:
        return (route: Routes.depositForm, arguments: null);
      case AssetType.cash:
        return _transaction(cashInstrumentId);
      case AssetType.gold || AssetType.fx || AssetType.crypto:
        type = t;
        query = '';
        notifyListeners();
        return null;
    }
  }

  /// Back from step 2 to step 1; on step 1 the screen pops instead.
  void back() {
    type = null;
    query = '';
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  /// Instruments of the chosen type, filtered by the crypto search box.
  List<Instrument> get options {
    if (type == null) return const [];
    final q = query.trim().toLowerCase();
    return instrumentsOfType(type!)
        .where((i) => q.isEmpty || '${i.id} ${i.name}'.toLowerCase().contains(q))
        .toList();
  }

  /// Step 2 tap: S5 to record a purchase, on the existing holding if there is
  /// one, so the same instrument is never added twice (US-4.2).
  AddHoldingNext chooseInstrument(Instrument i) => _transaction(i.id);

  AddHoldingNext _transaction(String instrumentId) => (
    route: Routes.transaction,
    arguments: TransactionFormArgs(
      instrumentId: instrumentId,
      holdingId: portfolio.holdingForInstrument(instrumentId)?.id,
    ),
  );

  @override
  void dispose() {
    portfolio.removeListener(notifyListeners);
    super.dispose();
  }
}
