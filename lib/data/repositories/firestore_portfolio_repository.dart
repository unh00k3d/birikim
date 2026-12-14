import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import 'background_writes.dart';
import 'portfolio_repository.dart';

/// Firestore implementation (stage 5). The user's holdings and transactions:
///
///   users/{uid}/holdings/{holdingId}
///   users/{uid}/transactions/{txId}   (holdingId field links to the holding)
///
/// Firestore's offline persistence (on by default on Android/iOS) makes all
/// writes work offline; `hasPendingWrites` drives the "Senkronizasyon
/// bekliyor" marker. Saves return once the write is queued on the device
/// and never wait for the server ([BackgroundWrites]). See
/// docs/06-data-model.md.
class FirestorePortfolioRepository implements PortfolioRepository {
  FirestorePortfolioRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  final _writes = BackgroundWrites();

  @override
  Stream<Object> get writeErrors => _writes.errors;

  @override
  bool get syncsWithServer => true;

  CollectionReference<Map<String, dynamic>> _holdings(String uid) =>
      _db.collection('users/$uid/holdings');
  CollectionReference<Map<String, dynamic>> _txs(String uid) =>
      _db.collection('users/$uid/transactions');

  // No orderBy: pending serverTimestamps are null offline. Sort in the UI.
  @override
  Stream<List<Holding>> watchHoldings(String uid) =>
      _holdings(uid)
          .snapshots()
          .map((s) => [for (final d in s.docs) Holding.fromMap(d.id, d.data())]);

  /// With metadata changes, so a transaction's pending mark clears as soon
  /// as the server has it, even though its data did not change.
  @override
  Stream<List<PortfolioTransaction>> watchTransactions(String uid) =>
      _txs(uid)
          .snapshots(includeMetadataChanges: true)
          .map(
            (s) => [
              for (final d in s.docs)
                transactionFromDoc(d.id, d.data(), hasPendingWrites: d.metadata.hasPendingWrites),
            ],
          );

  /// One transaction document: `pendingSync` while the change waits on the
  /// device for the server (US-5.5).
  static PortfolioTransaction transactionFromDoc(
    String id,
    Map<String, dynamic> data, {
    required bool hasPendingWrites,
  }) => PortfolioTransaction.fromMap(
    id,
    data,
    createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    pendingSync: hasPendingWrites,
  );

  /// Creates a market holding and returns its id.
  @override
  Future<String> addMarketHolding(String uid, String instrumentId, {String? title}) async {
    final ref = _holdings(uid).doc();
    _writes.start(
      'addMarketHolding',
      ref.set({
        ...MarketHolding(id: ref.id, instrumentId: instrumentId, title: title).toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      }),
    );
    return ref.id;
  }

  @override
  Future<String> addDeposit(String uid, DepositHolding d) async {
    final ref = _holdings(uid).doc();
    _writes.start('addDeposit', ref.set({...d.toMap(), 'createdAt': FieldValue.serverTimestamp()}));
    return ref.id;
  }

  @override
  Future<void> updateDeposit(String uid, DepositHolding d) async =>
      _writes.start('updateDeposit', _holdings(uid).doc(d.id).update(d.toMap()));

  /// Deletes a holding and all of its transactions in one batch. Offline,
  /// the query is answered from the device cache and the batch waits there
  /// for the server like every other write.
  @override
  Future<void> deleteHolding(String uid, String holdingId) async {
    final txs = await _txs(uid).where('holdingId', isEqualTo: holdingId).get();
    final batch = _db.batch();
    for (final d in txs.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_holdings(uid).doc(holdingId));
    _writes.start('deleteHolding', batch.commit());
  }

  /// Firestore makes document ids on the device, also offline.
  @override
  String newTransactionId(String uid) => _txs(uid).doc().id;

  @override
  Future<void> addTransaction(String uid, PortfolioTransaction t) async => _writes.start(
    'addTransaction',
    _txs(uid).doc(t.id).set({...t.toMap(), 'createdAt': FieldValue.serverTimestamp()}),
  );

  @override
  Future<void> updateTransaction(String uid, PortfolioTransaction t) async =>
      _writes.start('updateTransaction', _txs(uid).doc(t.id).update(t.toMap()));

  @override
  Future<void> deleteTransaction(String uid, String txId) async =>
      _writes.start('deleteTransaction', _txs(uid).doc(txId).delete());

  /// "Hesabı ve tüm verileri sil" — removes every document of the user.
  @override
  Future<void> synced() => _db.waitForPendingWrites();

  @override
  Future<void> deleteAllUserData(String uid) async {
    // Read from the server, so documents another device added are deleted
    // too; fails offline rather than leaving them behind.
    const server = GetOptions(source: Source.server);
    final refs = [
      for (final d in (await _txs(uid).get(server)).docs) d.reference,
      for (final d in (await _holdings(uid).get(server)).docs) d.reference,
      _db.doc('users/$uid'),
    ];
    // A batch takes at most 500 writes.
    for (var i = 0; i < refs.length; i += _batchLimit) {
      final batch = _db.batch();
      for (final r in refs.skip(i).take(_batchLimit)) {
        batch.delete(r);
      }
      await batch.commit();
    }
  }

  static const _batchLimit = 450;
}
