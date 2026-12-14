import 'dart:async';

import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import 'portfolio_repository.dart';

/// Stage 1–3 storage: plain lists in memory, optionally seeded with sample
/// data. Everything is lost when the app restarts. Single user, so `uid` is
/// ignored.
class InMemoryPortfolioRepository implements PortfolioRepository {
  InMemoryPortfolioRepository({
    List<Holding> holdings = const [],
    List<PortfolioTransaction> transactions = const [],
  }) : _holdings = [...holdings],
       _txs = [...transactions];

  final List<Holding> _holdings;
  final List<PortfolioTransaction> _txs;
  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;

  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${_nextId++}';

  /// Emits the current value immediately, then after every change. Subscribes
  /// to changes synchronously on listen, so no update can slip through.
  Stream<T> _watch<T>(T Function() read) {
    StreamSubscription<void>? sub;
    late final StreamController<T> c;
    c = StreamController<T>(
      onListen: () {
        c.add(read());
        sub = _changes.stream.listen((_) => c.add(read()));
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  void _changed() => _changes.add(null);

  /// Memory writes cannot fail.
  @override
  Stream<Object> get writeErrors => const Stream.empty();

  @override
  bool get syncsWithServer => false;

  @override
  Stream<List<Holding>> watchHoldings(String uid) => _watch(() => List.unmodifiable(_holdings));

  @override
  Stream<List<PortfolioTransaction>> watchTransactions(String uid) =>
      _watch(() => List.unmodifiable(_txs));

  @override
  Future<String> addMarketHolding(String uid, String instrumentId, {String? title}) async {
    final h = MarketHolding(id: _id('h'), instrumentId: instrumentId, title: title);
    _holdings.add(h);
    _changed();
    return h.id;
  }

  @override
  Future<String> addDeposit(String uid, DepositHolding d) async {
    final h = DepositHolding(
      id: _id('h'),
      bank: d.bank,
      principal: d.principal,
      ratePct: d.ratePct,
      startDate: d.startDate,
      termDays: d.termDays,
      note: d.note,
    );
    _holdings.add(h);
    _changed();
    return h.id;
  }

  @override
  Future<void> updateDeposit(String uid, DepositHolding d) async {
    final i = _holdings.indexWhere((h) => h.id == d.id);
    if (i >= 0) _holdings[i] = d;
    _changed();
  }

  @override
  Future<void> deleteHolding(String uid, String holdingId) async {
    _holdings.removeWhere((h) => h.id == holdingId);
    _txs.removeWhere((t) => t.holdingId == holdingId);
    _changed();
  }

  @override
  String newTransactionId(String uid) => _id('t');

  @override
  Future<void> addTransaction(String uid, PortfolioTransaction t) async {
    _txs.add(
      PortfolioTransaction(
        id: t.id,
        holdingId: t.holdingId,
        date: t.date,
        side: t.side,
        quantity: t.quantity,
        price: t.price,
        fee: t.fee,
        note: t.note,
        createdAt: DateTime.now(),
      ),
    );
    _changed();
  }

  @override
  Future<void> updateTransaction(String uid, PortfolioTransaction t) async {
    final i = _txs.indexWhere((x) => x.id == t.id);
    if (i >= 0) _txs[i] = t;
    _changed();
  }

  @override
  Future<void> deleteTransaction(String uid, String txId) async {
    _txs.removeWhere((t) => t.id == txId);
    _changed();
  }

  @override
  Future<void> synced() async {}

  @override
  Future<void> deleteAllUserData(String uid) async {
    _holdings.clear();
    _txs.clear();
    _changed();
  }
}
