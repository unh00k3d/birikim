import 'package:flutter/foundation.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/instrument.dart';
import '../shared/portfolio_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';

/// Where S4 continues once the user has made a choice: a named route and its
/// arguments, opened with `pushReplacementNamed` (docs/05-architecture.md).
typedef AddHoldingNext = ({String route, Object? arguments});

/// One row of the S4 instrument list, ready to show.
@immutable
class InstrumentOption {
  const InstrumentOption({
    required this.instrument,
    required this.subtitle,
    required this.held,
    required this.price,
  });

  final Instrument instrument;

  /// "15 gram elde" when held; otherwise "Birim: adet", the ticker for
  /// crypto, or the fund / company name.
  final String subtitle;

  /// Shows the "Portföyde" chip; choosing it adds to the existing holding.
  final bool held;

  /// Current ₺ price, e.g. "6.410,00 ₺"; "—" when no price is known.
  final String price;
}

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
      case AssetType.gold || AssetType.fx || AssetType.fund || AssetType.stock || AssetType.crypto:
        type = t;
        query = '';
        notifyListeners();
        if (t == AssetType.fund || t == AssetType.stock) {
          portfolio.prefetchPrices(instrumentsOfType(t).map((i) => i.id));
        }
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

  /// Crypto has a search field ("Ara: BTC, Ethereum…"); the short gold and
  /// FX lists don't (handoff S4).
  bool get hasSearch => type == AssetType.crypto;

  /// Instruments of the chosen type, filtered by the search box on id or
  /// name, ignoring case with Turkish rules (I/ı, İ/i).
  List<Instrument> get options {
    if (type == null) return const [];
    final q = _fold(query.trim());
    return instrumentsOfType(type!)
        .where((i) => q.isEmpty || _fold('${i.id} ${i.name}').contains(q))
        .toList();
  }

  /// [options] with the price and whether each one is already held.
  List<InstrumentOption> get rows => [
    for (final i in options)
      if (portfolio.holdingForInstrument(i.id) case final h?)
        _row(
          i,
          held: true,
          sub: '${_quantity(i, portfolio.results[h.id]?.quantity)} ${i.unit} elde',
        )
      else
        _row(i, held: false, sub: _unheldSub(i)),
  ];

  /// True on step 2 when the search matches nothing: "Sonuç yok".
  bool get noResults => type != null && options.isEmpty;

  /// Caption under the list: when the prices are from, and what choosing a
  /// held instrument does.
  String get footnote {
    const held = 'Portföyde olanı seçerseniz mevcut varlığa işlem eklenir.';
    final snapshot = portfolio.priceSnapshot;
    if (snapshot.prices.isEmpty) return held;
    final at = snapshot.asOf;
    final now = DateTime.now();
    final today = at.year == now.year && at.month == now.month && at.day == now.day;
    return 'Fiyatlar ${today ? f.time(at) : f.dateTime(at)} itibarıyla. $held';
  }

  InstrumentOption _row(Instrument i, {required bool held, required String sub}) {
    final price = portfolio.priceSnapshot[i.id];
    return InstrumentOption(
      instrument: i,
      subtitle: sub,
      held: held,
      price: price == null ? '—' : f.price(price, decimals: i.priceDecimals),
    );
  }

  /// Funds and stocks: their name; crypto: the ticker; others: the unit.
  static String _unheldSub(Instrument i) => switch (i.type) {
    AssetType.fund || AssetType.stock => i.title ?? 'Birim: ${i.unit}',
    AssetType.crypto => i.unit,
    _ => 'Birim: ${i.unit}',
  };

  static String _quantity(Instrument i, double? q) =>
      f.quantity(q ?? 0, maxDecimals: i.maxDecimals);

  static String _fold(String s) => s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

  /// Step 2 tap: S5 to record a purchase, on the existing holding if there is
  /// one, so the same instrument is never added twice (US-4.2).
  /// Funds and stocks are priced on demand: their price is fetched here so
  /// S5 can prefill it once it arrives.
  AddHoldingNext chooseInstrument(Instrument i) {
    if (i.isListed) portfolio.watchPrice(i.id);
    return _transaction(i.id, title: i.title);
  }

  AddHoldingNext _transaction(String instrumentId, {String? title}) {
    final held = portfolio.holdingForInstrument(instrumentId);
    return (
      route: Routes.transaction,
      arguments: TransactionFormArgs(
        instrumentId: instrumentId,
        holdingId: held?.id,
        title: held?.title ?? title,
      ),
    );
  }

  @override
  void dispose() {
    portfolio.removeListener(notifyListeners);
    super.dispose();
  }
}
