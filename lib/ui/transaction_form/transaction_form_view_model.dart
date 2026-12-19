import 'package:flutter/foundation.dart';

import '../../core/format/tr_format.dart' as f;
import '../../data/repositories/portfolio_repository.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/models/price_snapshot.dart';
import '../../domain/services/portfolio_calculator.dart';

/// Arguments for the S5 route.
class TransactionFormArgs {
  const TransactionFormArgs({
    required this.instrumentId,
    this.holdingId,
    this.side = TxSide.buy,
    this.editing,
    this.title,
  });

  /// Opens S5 on an existing transaction [tx] of [instrumentId] to edit or
  /// delete it (S3 → S5, US-3.4).
  TransactionFormArgs.edit(PortfolioTransaction tx, {required String instrumentId, String? title})
    : this(
        instrumentId: instrumentId,
        holdingId: tx.holdingId,
        side: tx.side,
        editing: tx,
        title: title,
      );

  final String instrumentId;

  /// Null when this is the first purchase of a new holding (S4 → S5).
  final String? holdingId;
  final TxSide side;

  /// Set when editing an existing transaction.
  final PortfolioTransaction? editing;

  /// Fund or company name of a fund / stock picked on S4, saved on the new
  /// holding.
  final String? title;
}

/// The S5 inputs, for marking the one an error is about.
enum TxField { date, quantity, price, fee }

/// S5 — add / edit a buy or sell (spec §5 S5, handoff "S5").
class TransactionFormViewModel extends ChangeNotifier {
  TransactionFormViewModel({
    required this.uid,
    required this.args,
    required PortfolioRepository repository,
    required this.existing,
    required this.marketPriceOn,
    this.priceDayOf,
    this.prices,
    this.isOffline,
    this.pastPriceOn,
    this.cachedPriceAt,
  }) : _repo = repository,
       side = instrumentById(args.instrumentId).type == AssetType.cash
           ? TxSide.buy
           : args.editing?.side ?? args.side,
       date = args.editing?.date ?? dayOnly(DateTime.now()) {
    final e = args.editing;
    if (e != null) {
      // Exactly as stored, so saving the edit unchanged changes nothing.
      // The price reads as it did when entered (a prefilled price is kept
      // with all its digits) and stays exact while left as shown.
      quantityText = f.inputNumber(e.quantity);
      priceText = f.priceInput(e.price, decimals: instrument.priceDecimals);
      _exactPrice = e.price;
      _exactPriceText = priceText;
      feeText = e.fee == 0 ? '' : f.inputNumber(e.fee, minDecimals: 2);
      note = e.note;
      priceTouched = true;
    } else {
      _prefillPrice();
    }
    prices?.addListener(_onPricesChanged);
    _lookUpPastPrice(); // an edited transaction's day: for the hint only
  }

  /// Notifies when market prices change (the portfolio's live prices), so an
  /// untouched price follows a refresh that lands while the form is open.
  final Listenable? prices;

  /// True while the device has no connection; [prices] notifies when it
  /// changes, so the offline note comes and goes with it.
  final bool Function()? isOffline;

  final String uid;
  final TransactionFormArgs args;
  final PortfolioRepository _repo;
  final List<PortfolioTransaction> existing;

  /// ₺ market price of an instrument on a day (today = live), or null.
  final double? Function(String instrumentId, DateTime day) marketPriceOn;

  /// Funds and stocks: the day their latest price is for, or null.
  final DateTime? Function(String instrumentId)? priceDayOf;

  /// The stored price of an instrument on a past day (or the nearest
  /// earlier day), from the price history; null when there is none.
  final Future<DayPrice?> Function(String instrumentId, DateTime day)? pastPriceOn;

  /// When today's price of an instrument is a last known one rather than
  /// live (its fetch failed, or the device is offline): when it was
  /// fetched. Null for a live price.
  final DateTime? Function(String instrumentId)? cachedPriceAt;

  /// Past-date prices found so far, by day, and the days being looked up.
  final _pastPrices = <DateTime, DayPrice>{};
  final _lookingUp = <DateTime>{};
  bool _disposed = false;

  TxSide side;
  DateTime date;
  String quantityText = '', priceText = '', feeText = '', note = '';
  bool priceTouched = false;
  bool saving = false;

  /// The unrounded market price behind the price field's text while it
  /// still shows the prefilled price, and that text.
  double? _exactPrice;
  String? _exactPriceText;

  /// The first validation error, shown in the error box after a failed save
  /// until the next edit.
  String? error;

  /// Counts failed saves, so the error box shakes again even when the
  /// message is the same.
  int errorCount = 0;

  /// The field [error] is about; its border turns `negative` until the next
  /// edit (handoff "Validation").
  TxField? errorField;

  bool get quantityInvalid => errorField == TxField.quantity;
  bool get priceInvalid => errorField == TxField.price;

  Instrument get instrument => instrumentById(args.instrumentId, title: args.title);

  /// TL cash: one "Tutar (₺)" field, always a buy at 1 ₺, no fee or note.
  bool get isCash => instrument.type == AssetType.cash;
  bool get isEditing => args.editing != null;

  /// Top bar title (handoff S5).
  String get title {
    if (isEditing) return 'İşlemi düzenle';
    if (isCash) return 'Nakit ekle';
    return side == TxSide.buy ? 'Alış ekle' : 'Satış ekle';
  }

  /// "Miktar (adet)", "Miktar (USD)"; "Tutar (₺)" for cash.
  String get quantityLabel => isCash ? 'Tutar (₺)' : 'Miktar (${instrument.unit})';

  double? get quantity => f.parseNumber(quantityText);
  double? get price {
    if (isCash) return 1;
    final exact = _exactPrice;
    if (exact != null && priceText == _exactPriceText) return exact;
    return f.parseNumber(priceText);
  }

  double get fee => isCash ? 0 : f.parseNumber(feeText) ?? 0;

  bool get _isToday => date == dayOnly(DateTime.now());

  /// The market price on the chosen date, for the prefill and the hint:
  /// today's live price, or the stored price of a past day; null when no
  /// price is known (or not looked up yet).
  double? get marketPrice {
    if (isCash) return null;
    return _isToday ? marketPriceOn(args.instrumentId, date) : _pastPrices[date]?.price;
  }

  /// The line under the price: today's market price for gold, FX and
  /// crypto; the last published price (fund) or close (stock) and its day
  /// for listed instruments; for a past date, the stored price and the day
  /// it is for. Null when there is no market price.
  String? get marketHint {
    final p = marketPrice;
    if (p == null) return null;
    final shown = f.price(p, decimals: instrument.priceDecimals);
    if (!_isToday) return '${f.date(_pastPrices[date]!.day)} tarihli yaklaşık fiyat: $shown.';
    final day = priceDayOf?.call(args.instrumentId);
    final on = day == null ? '' : ' (${f.date(day)})';
    if (instrument.type == AssetType.fund) return 'Son fiyat$on: $shown.';
    if (instrument.type == AssetType.stock) return 'Son kapanış$on: $shown.';
    // Only a jeweller's price differs from the market's in a known way.
    final change = instrument.type == AssetType.gold
        ? 'Kuyumcu fiyatınız farklıysa değiştirin.'
        : 'Fiyatınız farklıysa değiştirin.';
    final at = cachedPriceAt?.call(args.instrumentId);
    if (at != null) return 'Son bilinen fiyat (${f.dateTime(at)}): $shown. $change';
    if (isOffline?.call() ?? false) return 'Son bilinen fiyat: $shown. $change';
    return 'Bugünün piyasa fiyatı: $shown. $change';
  }

  /// The note above "Kaydet" while offline (handoff S5 "Offline note"). A
  /// backend that syncs says the save goes out on reconnect; one that keeps
  /// the portfolio on the device only says it is saved.
  String? get offlineNote {
    if (!(isOffline?.call() ?? false)) return null;
    return _repo.syncsWithServer
        ? 'Çevrimdışısınız. İşlem kaydedilir ve bağlantı gelince otomatik senkronize edilir.'
        : 'Çevrimdışısınız. İşlem kaydedilir.';
  }

  /// Placeholder of the note field: where the instrument is usually bought
  /// (a jeweller only for gold).
  String get noteHint => switch (instrument.type) {
    AssetType.gold => 'ör. Kuyumcu',
    AssetType.fx => 'ör. Döviz bürosu',
    AssetType.crypto => 'ör. Borsa',
    _ => 'ör. Banka',
  };

  /// "Bu tarih 10 yıldan eski" warning.
  bool get dateIsVeryOld =>
      date.isBefore(dayOnly(DateTime.now()).subtract(const Duration(days: 3652)));

  /// The holding the transaction belongs to; null before a first purchase.
  String? get _holdingId => args.holdingId ?? args.editing?.holdingId;

  /// Transactions of the holding other than the one being edited.
  List<PortfolioTransaction> get _others =>
      existing.where((t) => t.id != args.editing?.id).toList();

  /// "O tarihte elde" — quantity held on the chosen date.
  double get heldOnDate => PortfolioCalculator.quantityOn(_others, date);

  ({double amount, double total})? get _trade {
    final q = quantity, p = price;
    if (q == null || p == null || q <= 0 || p <= 0) return null;
    return PortfolioCalculator.tradeTotal(side, quantity: q, price: p, fee: fee);
  }

  /// Live summary: Tutar (quantity × price); null until both are entered.
  double? get amount => _trade?.amount;

  /// Live summary: Toplam (fee added to buys, deducted from sells).
  double? get total => _trade?.total;

  /// Live summary for sells: "Gerçekleşecek kâr/zarar".
  /// Null until quantity and price are entered, or when the sale is larger
  /// than what is held on the date.
  double? get realisedPreview {
    final q = quantity, p = price;
    if (side != TxSide.sell || q == null || p == null || q <= 0 || p <= 0) return null;
    return PortfolioCalculator.realisedOnSell(_others, date: date, quantity: q, price: p, fee: fee);
  }

  void setSide(TxSide s) {
    side = s;
    error = null;
    errorField = null;
    notifyListeners();
  }

  void setDate(DateTime d) {
    _set(() {
      date = dayOnly(d);
      if (!priceTouched) _prefillPrice();
    });
    _lookUpPastPrice();
  }

  void setQuantity(String v) => _set(() => quantityText = v);
  void setPrice(String v) => _set(() {
    priceText = v;
    priceTouched = true;
  });
  void setFee(String v) => _set(() => feeText = v);
  void setNote(String v) => _set(() => note = v.length > 60 ? v.substring(0, 60) : v);

  /// Applies an edit; any edit clears the error box, as in the prototype.
  void _set(VoidCallback change) {
    change();
    error = null;
    errorField = null;
    notifyListeners();
  }

  void _onPricesChanged() {
    if (!priceTouched) _prefillPrice();
    // A history download may have ended: a past date without a price yet
    // is looked up again.
    _lookUpPastPrice();
    // The hint under the price shows the new price too, and the offline
    // note follows the connection.
    notifyListeners();
  }

  /// Looks up the stored price of a past [date] until one is found; when
  /// it arrives and the date is still the same, an untouched price takes it.
  Future<void> _lookUpPastPrice() async {
    final lookUp = pastPriceOn, day = date;
    if (lookUp == null || isCash || _isToday) return;
    if (_pastPrices.containsKey(day) || !_lookingUp.add(day)) return;
    DayPrice? got;
    try {
      got = await lookUp(args.instrumentId, day);
    } catch (_) {
      // no prefill; the user types the price
    } finally {
      _lookingUp.remove(day);
    }
    if (_disposed || got == null) return;
    _pastPrices[day] = got;
    if (date != day) return;
    if (!priceTouched) _prefillPrice();
    notifyListeners();
  }

  /// Puts the market price of the chosen date in the price field, or
  /// clears it when there is none for the user to fill in.
  ///
  /// The field shows the price like the hint (to kuruş, 6 decimals for
  /// funds), but a price left as prefilled is saved with all its digits,
  /// so a buy at market starts at zero gain.
  void _prefillPrice() {
    final p = _exactPrice = marketPrice;
    priceText = p == null ? '' : f.priceInput(p, decimals: instrument.priceDecimals);
    _exactPriceText = priceText;
  }

  PortfolioTransaction _draft(String holdingId, {String? id}) => PortfolioTransaction(
    id: id ?? args.editing?.id ?? '_draft',
    holdingId: holdingId,
    date: date,
    side: side,
    quantity: quantity ?? 0,
    price: price ?? 0,
    fee: fee,
    note: note.trim(),
    // None for a new one: like a write not yet synced, it is the newest of
    // its day (sortedByDate), also after other transactions saved offline.
    createdAt: args.editing?.createdAt,
  );

  /// First validation error (shown in the error box) and the field it is
  /// about, or null. Rules and copy in the prototype's order (handoff S5
  /// "Error box"). Selling more than is held marks the quantity.
  ({String message, TxField field})? validate() {
    final q = quantity, p = price;
    if (date.isAfter(dayOnly(DateTime.now()))) {
      return (message: 'Tarih bugünden sonra olamaz.', field: TxField.date);
    }
    if (q == null || q <= 0) {
      return (
        message: isCash ? 'Tutar sıfırdan büyük olmalı.' : 'Miktar sıfırdan büyük olmalı.',
        field: TxField.quantity,
      );
    }
    if (instrument.wholeUnits && q != q.roundToDouble()) {
      return (message: '${instrument.name} için miktar tam sayı olmalı.', field: TxField.quantity);
    }
    if (p == null || p <= 0) {
      return (message: 'Birim fiyat sıfırdan büyük olmalı.', field: TxField.price);
    }
    if (fee < 0) return (message: 'Komisyon negatif olamaz.', field: TxField.fee);
    if (side == TxSide.sell && q > heldOnDate + 1e-9) {
      return (
        message:
            'Bu tarihte en fazla ${f.quantity(heldOnDate, maxDecimals: instrument.maxDecimals)} '
            '${instrument.unit} satabilirsiniz.',
        field: TxField.quantity,
      );
    }
    final all = [..._others, _draft(_holdingId ?? '_new')];
    if (!PortfolioCalculator.quantityNeverNegative(all)) {
      return (
        message: 'Bu değişiklik sonraki bir satışta eldeki miktarı negatife düşürür.',
        field: TxField.quantity,
      );
    }
    return null;
  }

  /// Returns the ids of the holding and of the saved transaction (new or
  /// edited), so S3 can flash its row; null on validation failure.
  Future<({String holdingId, String transactionId})?> save() async {
    final invalid = validate();
    error = invalid?.message;
    errorField = invalid?.field;
    if (invalid != null) {
      errorCount++;
      notifyListeners();
      return null;
    }
    saving = true;
    notifyListeners();
    try {
      final holdingId =
          _holdingId ?? await _repo.addMarketHolding(uid, args.instrumentId, title: args.title);
      final tx = _draft(holdingId, id: args.editing?.id ?? _repo.newTransactionId(uid));
      // Don't await server acknowledgement: offline writes resolve only on
      // reconnect. The local cache updates immediately.
      if (isEditing) {
        _repo.updateTransaction(uid, tx);
      } else {
        _repo.addTransaction(uid, tx);
      }
      return (holdingId: holdingId, transactionId: tx.id);
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  /// Toast after a successful save.
  String get savedMessage => isEditing ? 'İşlem güncellendi.' : 'İşlem kaydedildi.';

  /// "İşlemi sil" (after the confirm sheet). Returns the holding id, or null
  /// when a later sell depends on this buy: the error box says so (US-5.6).
  Future<String?> delete() async {
    final tx = args.editing!;
    if (!PortfolioCalculator.quantityNeverNegative(_others)) {
      error = 'Bu alış silinemez: sonraki bir satış bu miktara dayanıyor. Önce satışı düzenleyin.';
      errorCount++;
      notifyListeners();
      return null;
    }
    // Not awaited, like save: offline deletes resolve only on reconnect.
    _repo.deleteTransaction(uid, tx.id);
    return tx.holdingId;
  }

  @override
  void dispose() {
    _disposed = true;
    prices?.removeListener(_onPricesChanged);
    super.dispose();
  }
}
