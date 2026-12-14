import 'dart:async';

import '../../domain/models/app_user.dart';
import '../../domain/models/holding.dart';
import 'portfolio_repository.dart';

/// Moves a portfolio kept on the device without an account (the sqflite
/// backend, the default before Firebase) into the signed-in account, then
/// clears it from the device, so it moves once and only once.
///
/// Safe to run again after an interruption: transactions keep their ids
/// and one the account already has is not written again (the rules only
/// let a create set createdAt), market holdings join the account's holding of the same instrument and a
/// deposit with the same terms is not added twice. The device copy is only
/// cleared once the account has every write on its server; if one is
/// rejected the device keeps its copy and the next start tries again.
class LocalDataImport {
  LocalDataImport({required this._device, required this._account});

  final PortfolioRepository _device;
  final PortfolioRepository _account;

  /// Imports into [uid] and returns how many holdings came from the device
  /// (0 when there was nothing to import).
  Future<int> run(String uid) async {
    final local = AppUser.local.uid;
    final holdings = await _device.watchHoldings(local).first;
    if (holdings.isEmpty) return 0;
    final txs = await _device.watchTransactions(local).first;
    final existing = [...await _account.watchHoldings(uid).first];
    final had = {for (final t in await _account.watchTransactions(uid).first) t.id};

    var rejected = false;
    final ids = <String, String>{};
    final errors = _account.writeErrors.listen((_) => rejected = true);
    try {
      for (final h in holdings) {
        ids[h.id] = await _holdingIn(uid, h, existing);
      }
      for (final t in txs) {
        final holdingId = ids[t.holdingId];
        if (holdingId == null) continue; // an orphan; the device had no holding for it
        if (had.contains(t.id)) continue; // moved by an earlier, interrupted run
        await _account.addTransaction(uid, t.copyWith(holdingId: holdingId));
      }
      await _account.synced();
      await Future<void>.delayed(Duration.zero); // let a rejection be reported
    } finally {
      await errors.cancel();
    }
    // A rejected write is also rolled back in the account, which may be
    // seen before the error is reported: check that every transaction is
    // there before the device copy goes.
    final stored = {for (final t in await _account.watchTransactions(uid).first) t.id};
    if (rejected || !txs.every((t) => !ids.containsKey(t.holdingId) || stored.contains(t.id))) {
      throw StateError('The account rejected part of the imported portfolio.');
    }
    await _device.deleteAllUserData(local);
    return holdings.length;
  }

  Future<String> _holdingIn(String uid, Holding h, List<Holding> existing) async {
    switch (h) {
      case MarketHolding():
        for (final e in existing) {
          if (e is MarketHolding && e.instrumentId == h.instrumentId) return e.id;
        }
        final id = await _account.addMarketHolding(uid, h.instrumentId, title: h.title);
        existing.add(MarketHolding(id: id, instrumentId: h.instrumentId, title: h.title));
        return id;
      case DepositHolding():
        for (final e in existing) {
          if (e is DepositHolding && _sameTerms(e, h)) return e.id;
        }
        return _account.addDeposit(uid, h);
    }
  }

  static bool _sameTerms(DepositHolding a, DepositHolding b) =>
      a.bank == b.bank &&
      a.principal == b.principal &&
      a.ratePct == b.ratePct &&
      a.startDate == b.startDate &&
      a.termDays == b.termDays &&
      a.note == b.note;
}
