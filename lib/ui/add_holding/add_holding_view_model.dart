import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../data/repositories/listed_catalog_repository.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/price_snapshot.dart';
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

/// Where a BIST ticker check typed into the stock search stands.
enum StockLookup { idle, searching, found, notFound, failed }

/// S4 — two steps: pick an asset type, then an instrument.
/// Deposit → deposit form; TL cash → straight to S5 in cash mode.

class AddHoldingViewModel extends ChangeNotifier {
  AddHoldingViewModel({required this.portfolio, ListedCatalogRepository? catalog})
    : catalog = catalog ?? SampleListedCatalog() {
    portfolio.addListener(notifyListeners);
  }

  /// Prices and holdings; S4 rebuilds when they change.
  final PortfolioViewModel portfolio;

  /// TEFAS fund list and BIST ticker checks for the search.
  final ListedCatalogRepository catalog;

  /// Wait after the last keystroke before a network search.
  static const searchDelay = Duration(milliseconds: 400);

  /// Fund search: TEFAS's whole list, loaded on the first search.
  List<FundInfo>? _funds;
  bool fundsLoading = false, fundsFailed = false;

  /// Stock search: a ticker outside the popular list is checked by fetching
  /// its last close.
  StockLookup stockLookup = StockLookup.idle;
  String? lookedUpTicker;
  Timer? _searchTimer;

  /// Bumped by every new query or type, so a check that comes back late
  /// for an earlier one is dropped.
  int _searchGen = 0;

  /// What a finished search found ("SAHOL bulundu", "12 fon bulundu"), for
  /// screen readers: the status line just disappears then. [announcements]
  /// counts them, so the same message is spoken again.
  String? announcement;
  int announcements = 0;

  /// At most this many fund matches are listed.
  static const maxFundResults = 30;

  AssetType? type;
  String query = '';
  bool _disposed = false;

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
        _searchGen++;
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
    _searchGen++;
    _searchTimer?.cancel();
    stockLookup = StockLookup.idle;
    lookedUpTicker = null;
    notifyListeners();
  }

  /// Search field change. The network work waits for a pause in typing
  /// ([searchDelay]), so the status line changes once per search, not per
  /// keystroke; only the first fund search loads the list at once.
  void setQuery(String q) {
    query = q;
    _searchGen++;
    _searchTimer?.cancel();
    stockLookup = StockLookup.idle;
    lookedUpTicker = null;
    if (q.trim().isNotEmpty) {
      if (type == AssetType.fund) {
        if (!fundsFailed) _loadFunds();
        _searchTimer = Timer(searchDelay, _searchFunds);
      } else if (type == AssetType.stock && _tickerToCheck != null) {
        _searchTimer = Timer(searchDelay, _lookUpStock);
      }
    }
    notifyListeners();
  }

  /// Typing paused on the fund list: after a failed load, try it again
  /// (once per pause, not per keystroke), and price the first matches.
  void _searchFunds() {
    if (_disposed) return;
    if (fundsFailed) _loadFunds();
    notifyListeners(); // "Sonuç yok" waits for the pause
    _prefetchFundResults();
  }

  /// Crypto, funds and stocks have a search field; the short gold and FX
  /// lists don't (handoff S4).
  bool get hasSearch =>
      type == AssetType.crypto || type == AssetType.fund || type == AssetType.stock;

  /// Placeholder of the search field.
  String get searchHint => switch (type) {
    AssetType.fund => 'Ara: fon kodu veya adı',
    AssetType.stock => 'Hisse kodu, ör. ASELS',
    _ => 'Ara: BTC, Ethereum…',
  };

  /// Screen-reader name of the search field.
  String get searchLabel => switch (type) {
    AssetType.fund => 'Fon ara',
    AssetType.stock => 'Hisse ara',
    _ => 'Kripto ara',
  };

  /// Instruments of the chosen type, filtered by the search box on code or
  /// name, ignoring case and dotted / dotless i. Funds search all of
  /// TEFAS once its list is in; a checked ticker joins the stock list.
  List<Instrument> get options {
    final t = type;
    if (t == null) return const [];
    final q = _fold(query.trim());
    if (q.isEmpty) return instrumentsOfType(t).toList();
    if (t == AssetType.fund && _funds != null) return _fundMatches(q);
    final matches = _popularMatches(t, q);
    if (t == AssetType.stock && stockLookup == StockLookup.found) {
      final ticker = lookedUpTicker!;
      if (!matches.any((i) => i.sourceKey == ticker)) matches.insert(0, stockInstrument(ticker));
    }
    return matches;
  }

  /// The fixed list (popular funds and stocks) matched on code or name.
  /// Listed ids carry a "fund:" / "stock:" prefix, so those match on the
  /// code (their name) and title instead.
  static List<Instrument> _popularMatches(AssetType t, String q) => instrumentsOfType(t)
      .where(
        (i) => _fold(i.isListed ? '${i.name} ${i.title ?? ''}' : '${i.id} ${i.name}').contains(q),
      )
      .toList();

  /// Codes starting with the query first, then names containing it.
  List<Instrument> _fundMatches(String q) {
    final byCode = <FundInfo>[], byName = <FundInfo>[];
    for (final f in _funds!) {
      if (_fold(f.code).startsWith(q)) {
        byCode.add(f);
      } else if (_fold(f.title).contains(q)) {
        byName.add(f);
      }
    }
    byCode.sort((a, b) => a.code.length.compareTo(b.code.length));
    return [
      for (final f in [...byCode, ...byName].take(maxFundResults))
        fundInstrument(f.code, title: f.title),
    ];
  }

  /// A line above the results while searching, or null.
  String? get searchStatus {
    if (query.trim().isEmpty) return null;
    if (type == AssetType.fund) {
      // A retry after a failure keeps the failure line, so it doesn't flip.
      if (fundsFailed) return 'Fon listesi alınamadı. Popüler fonlar arasında arandı.';
      if (fundsLoading) return 'Fon listesi yükleniyor…';
    }
    // A popular share already matches: no "Bulunamadı" for a half-typed
    // ticker or a company name.
    if (type == AssetType.stock && _popularMatches(AssetType.stock, _fold(query.trim())).isEmpty) {
      return switch (stockLookup) {
        StockLookup.searching => '${_tickerToCheck ?? ''} aranıyor…',
        StockLookup.notFound => 'Bulunamadı: $lookedUpTicker',
        StockLookup.failed => 'Hisse kontrol edilemedi. Bağlantınızı kontrol edin.',
        _ => null,
      };
    }
    return null;
  }

  /// The typed text as a ticker to check, when it looks like one (BIST
  /// tickers are 3–6 letters and digits, starting with a letter) and
  /// matches nothing in the popular list. Text with ç, ğ, ö, ş or ü is a
  /// company name, not a ticker; dropping those letters would check one
  /// the user never typed.
  String? get _tickerToCheck {
    final q = query.trim();
    if (!RegExp(r'^[A-Za-zıİ][A-Za-z0-9ıİ]{2,5}$').hasMatch(q)) return null;
    if (_popularMatches(AssetType.stock, _fold(q)).isNotEmpty) return null;
    return normaliseCode(q);
  }

  Future<void> _loadFunds() async {
    if (_funds != null || fundsLoading) return;
    fundsLoading = true;
    try {
      _funds = await catalog.funds();
      fundsFailed = false;
    } catch (_) {
      fundsFailed = true;
    } finally {
      fundsLoading = false;
    }
    if (_disposed) return;
    if (type == AssetType.fund && _funds != null && query.trim().isNotEmpty) {
      final n = options.length;
      if (n > 0) _announce('${f.quantity(n, maxDecimals: 0)} fon bulundu');
    }
    notifyListeners();
    _prefetchFundResults();
  }

  void _announce(String message) {
    announcement = message;
    announcements++;
  }

  /// Prices the first fund matches on screen.
  void _prefetchFundResults() {
    if (_disposed || type != AssetType.fund) return;
    portfolio.prefetchPrices(options.take(10).map((i) => i.id));
  }

  Future<void> _lookUpStock() async {
    final ticker = _tickerToCheck;
    if (_disposed || ticker == null) return;
    final gen = _searchGen;
    stockLookup = StockLookup.searching;
    notifyListeners();
    StockLookup result;
    ListedPrice? close;
    try {
      close = await catalog.stockClose(ticker);
      result = close == null ? StockLookup.notFound : StockLookup.found;
    } catch (_) {
      result = StockLookup.failed;
    }
    if (_disposed || gen != _searchGen) return; // typed on or left meanwhile
    if (close != null) portfolio.addListedPrices({stockId(ticker): close});
    stockLookup = result;
    lookedUpTicker = ticker;
    if (result == StockLookup.found) _announce('$ticker bulundu');
    notifyListeners();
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

  /// True on step 2 when the search matches nothing: "Sonuç yok". Not
  /// while a search is still running or has its own message, nor before
  /// typing pauses on a fund or stock search that may still find something.
  bool get noResults =>
      type != null && options.isEmpty && searchStatus == null && !(_searchTimer?.isActive ?? false);

  /// Caption under the list: when the prices are from, and what choosing a
  /// held instrument does.
  String get footnote {
    const held = 'Portföyde olanı seçerseniz mevcut varlığa işlem eklenir.';
    // Fund and stock prices are a day's price, not a live quote.
    if (type == AssetType.fund) return 'Fon fiyatları günde bir kez yayımlanır. $held';
    if (type == AssetType.stock) return 'Hisse fiyatları son seansın kapanışıdır. $held';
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

  /// Lower case with every I/İ/ı/i as "i", before lowercasing (Dart turns
  /// "İ" into "i" plus a combining dot): codes are ASCII but typed on a
  /// Turkish keyboard, so "ipb" finds IPB and "isik" finds "Işık".
  static String _fold(String s) => s.replaceAll(RegExp('[Iİı]'), 'i').toLowerCase();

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
    _disposed = true;
    _searchTimer?.cancel();
    portfolio.removeListener(notifyListeners);
    super.dispose();
  }
}
