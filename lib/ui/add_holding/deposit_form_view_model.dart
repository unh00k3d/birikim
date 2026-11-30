import 'package:flutter/foundation.dart';

import '../../core/format/tr_format.dart' as f;
import '../../data/repositories/portfolio_repository.dart';
import '../../domain/models/day.dart';
import '../../domain/models/holding.dart';
import '../../domain/services/portfolio_calculator.dart';

/// S4 deposit form — create or edit a vadeli mevduat (US-4.3, US-3.6).
class DepositFormViewModel extends ChangeNotifier {
  DepositFormViewModel({
    required this.uid,
    required PortfolioRepository repository,
    this.editing,
    DateTime? today,
  }) : _repo = repository,
       today = dayOnly(today ?? DateTime.now()) {
    startDate = this.today;
    final e = editing;
    if (e != null) {
      bank = e.bank;
      principalText = f.n2(e.principal);
      rateText = f.quantity(e.ratePct);
      startDate = dayOnly(e.startDate);
      note = e.note;
      if (presets.contains(e.termDays)) {
        preset = e.termDays;
      } else {
        preset = null;
        customText = '${e.termDays}';
      }
    }
  }

  /// Term chips "32 / 92 / 181 / 365"; the fifth chip is "Özel".
  static const presets = [32, 92, 181, 365];

  final String uid;
  final DepositHolding? editing;
  final PortfolioRepository _repo;

  /// Latest allowed start date.
  final DateTime today;

  String bank = '', principalText = '', rateText = '', note = '', customText = '';
  late DateTime startDate;

  /// Selected preset in days; null when "Özel" is selected. The design opens
  /// on 92 days.
  int? preset = 92;
  String? error;

  /// Failed saves so far; each one announces the error again.
  int errorCount = 0;

  /// True while a save is under way; the button is disabled so a second
  /// tap can't add the deposit twice.
  bool saving = false;

  bool get isEditing => editing != null;
  bool get isCustom => preset == null;

  /// "Vadeli mevduat" when adding, "Mevduatı düzenle" from S3.
  String get title => isEditing ? 'Mevduatı düzenle' : 'Vadeli mevduat';

  double? get principal => f.parseNumber(principalText);
  double? get rate => f.parseNumber(rateText);

  /// The term in days: the preset, or the whole number typed after "Özel".
  int? get termDays {
    if (!isCustom) return preset;
    final v = f.parseNumber(customText);
    return v == null || v != v.roundToDouble() ? null : v.toInt();
  }

  /// Live summary (Vade sonu, Vade sonu değeri, Brüt faiz getirisi); null
  /// until principal, rate and term are all valid.
  DepositQuote? get quote {
    final p = principal, r = rate, t = termDays;
    if (p == null || p <= 0 || r == null || r <= 0 || t == null || t <= 0) return null;
    return PortfolioCalculator.quoteDeposit(
      principal: p,
      ratePct: r,
      startDate: startDate,
      termDays: t,
    );
  }

  void setBank(String v) => _set(() => bank = v);
  void setPrincipal(String v) => _set(() => principalText = v);
  void setRate(String v) => _set(() => rateText = v);
  void setStartDate(DateTime d) => _set(() => startDate = dayOnly(d));
  void setNote(String v) => _set(() => note = v);
  void setCustom(String v) => _set(() => customText = v);

  /// A preset chip, or null for "Özel".
  void choosePreset(int? days) => _set(() => preset = days);

  void _set(VoidCallback change) {
    change();
    error = null;
    notifyListeners();
  }

  /// First validation error, in the order of the prototype, or null.
  String? validate() {
    if (bank.trim().isEmpty) return 'Banka adını girin.';
    if (principal == null || principal! <= 0) return 'Anapara sıfırdan büyük olmalı.';
    if (rate == null || rate! <= 0) return 'Faiz oranını girin.';
    if (startDate.isAfter(today)) return 'Başlangıç tarihi bugünden sonra olamaz.';
    if (termDays == null || termDays! <= 0) return 'Vade gün sayısını girin.';
    return null;
  }

  /// Saves the deposit and returns its id, or null on a validation error
  /// (then shown in the error box).
  Future<String?> save() async {
    if (saving) return null;
    error = validate();
    if (error != null) {
      errorCount++;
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
    // Don't wait for the server: offline writes only resolve on reconnect.
    if (editing != null) {
      _repo.updateDeposit(uid, d);
      return editing!.id;
    }
    saving = true;
    notifyListeners();
    try {
      return await _repo.addDeposit(uid, d);
    } finally {
      saving = false;
      notifyListeners();
    }
  }
}
