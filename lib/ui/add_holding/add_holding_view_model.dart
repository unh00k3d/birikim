import 'package:flutter/foundation.dart';

import '../../domain/models/asset_type.dart';
import '../../domain/models/instrument.dart';

/// S4 — two steps: pick an asset type, then an instrument.
/// Deposit → deposit form; TL cash → straight to S5 in cash mode.
class AddHoldingViewModel extends ChangeNotifier {
  AssetType? type;
  String query = '';

  int get step => type == null ? 1 : 2;

  void pickType(AssetType t) {
    type = t;
    query = '';
    notifyListeners();
  }

  void back() {
    type = null;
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
}
