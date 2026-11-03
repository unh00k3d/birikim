import 'package:flutter/foundation.dart';

import '../../core/format/tr_format.dart' as f;
import '../../data/repositories/portfolio_repository.dart';
import '../../domain/models/day.dart';
import '../../domain/models/holding.dart';

/// S4 deposit form — create or edit a vadeli mevduat.
class DepositFormViewModel extends ChangeNotifier {
  DepositFormViewModel({required this.uid, required PortfolioRepository repository, this.editing})
    : _repo = repository {
    final e = editing;
    if (e != null) {
      bank = e.bank;
      principalText = f.n2(e.principal);
      rateText = f.n2(e.ratePct);
      startDate = e.startDate;
      termDays = e.termDays;
      note = e.note;
    }
  }

  static const presets = [32, 92, 181, 365];

  final String uid;
  final DepositHolding? editing;
  final PortfolioRepository _repo;

  String bank = '', principalText = '', rateText = '', note = '';
  DateTime startDate = dayOnly(DateTime.now());
  int? termDays = 32;
  bool customTerm = false;
  String? error;

  double? get principal => f.parseNumber(principalText);
  double? get rate => f.parseNumber(rateText);

  /// Live summary: Vade sonu.
  DateTime? get maturity => termDays == null ? null : startDate.add(Duration(days: termDays!));

  /// Live summary: Vade sonu değeri.
  double? get valueAtMaturity => principal == null || rate == null || termDays == null
      ? null
      : principal! * (1 + rate! / 100 * termDays! / 365);

  void update(VoidCallback change) {
    change();
    error = null;
    notifyListeners();
  }

  String? validate() {
    if (bank.trim().isEmpty) return 'Banka adını girin.';
    if (principal == null || principal! <= 0) return 'Anapara sıfırdan büyük olmalı.';
    if (rate == null || rate! <= 0) return 'Faiz oranı sıfırdan büyük olmalı.';
    if (termDays == null || termDays! <= 0) return 'Vade gün sayısını girin.';
    if (startDate.isAfter(dayOnly(DateTime.now()))) {
      return 'Başlangıç tarihi bugünden sonra olamaz.';
    }
    return null;
  }

  /// Returns the holding id, or null on validation failure.
  Future<String?> save() async {
    error = validate();
    if (error != null) {
      notifyListeners();
      return null;
    }
    final d = DepositHolding(
      id: editing?.id ?? '',
      bank: bank.trim(),
      principal: principal!,
      ratePct: rate!,
      startDate: startDate,
      termDays: termDays!,
      note: note.trim(),
    );
    if (editing != null) {
      _repo.updateDeposit(uid, d);
      return editing!.id;
    }
    return _repo.addDeposit(uid, d);
  }
}
