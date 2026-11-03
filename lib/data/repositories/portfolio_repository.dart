import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';

/// The user's holdings and transactions in Firestore:
///
///   users/{uid}/holdings/{holdingId}
///   users/{uid}/transactions/{txId}   (holdingId field links to the holding)
///
/// Firestore's offline persistence (on by default on Android/iOS) makes all
/// writes work offline; `hasPendingWrites` drives the "Senkronizasyon
/// bekliyor" marker. See docs/06-data-model.md.
class PortfolioRepository {
  PortfolioRepository({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _holdings(String uid) =>
      _db.collection('users/$uid/holdings');
  CollectionReference<Map<String, dynamic>> _txs(String uid) =>
      _db.collection('users/$uid/transactions');

  // No orderBy: pending serverTimestamps are null offline. Sort in the UI.
  Stream<List<Holding>> watchHoldings(String uid) => _holdings(uid)
      .snapshots()
      .map((s) => [for (final d in s.docs) Holding.fromMap(d.id, d.data())]);

  Stream<List<PortfolioTransaction>> watchTransactions(String uid) => _txs(uid)
      .snapshots(includeMetadataChanges: true)
      .map((s) => [
            for (final d in s.docs)
              PortfolioTransaction.fromMap(
                d.id,
                d.data(),
                createdAt: (d.data()['createdAt'] as Timestamp?)?.toDate(),
                pendingSync: d.metadata.hasPendingWrites,
              ),
          ]);

  /// Creates a market holding and returns its id.
  Future<String> addMarketHolding(String uid, String instrumentId) async {
    final ref = _holdings(uid).doc();
    await ref.set({
      ...MarketHolding(id: ref.id, instrumentId: instrumentId).toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<String> addDeposit(String uid, DepositHolding d) async {
    final ref = _holdings(uid).doc();
    await ref.set({...d.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    return ref.id;
  }

  Future<void> updateDeposit(String uid, DepositHolding d) =>
      _holdings(uid).doc(d.id).update(d.toMap());

  /// Deletes a holding and all of its transactions in one batch.
  Future<void> deleteHolding(String uid, String holdingId) async {
    final txs = await _txs(uid).where('holdingId', isEqualTo: holdingId).get();
    final batch = _db.batch();
    for (final d in txs.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_holdings(uid).doc(holdingId));
    await batch.commit();
  }

  Future<void> addTransaction(String uid, PortfolioTransaction t) =>
      _txs(uid).add({...t.toMap(), 'createdAt': FieldValue.serverTimestamp()});

  Future<void> updateTransaction(String uid, PortfolioTransaction t) =>
      _txs(uid).doc(t.id).update(t.toMap());

  Future<void> deleteTransaction(String uid, String txId) => _txs(uid).doc(txId).delete();

  /// "Hesabı ve tüm verileri sil" — removes every document of the user.
  Future<void> deleteAllUserData(String uid) async {
    final batch = _db.batch();
    for (final d in (await _txs(uid).get()).docs) {
      batch.delete(d.reference);
    }
    for (final d in (await _holdings(uid).get()).docs) {
      batch.delete(d.reference);
    }
    batch.delete(_db.doc('users/$uid'));
    await batch.commit();
  }
}
