import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';

/// The user's holdings and transactions. ViewModels depend on this interface
/// only, so the storage can grow stage by stage without touching the UI:
///
/// | Stage | Implementation |
/// |---|---|
/// | 1–3 | [InMemoryPortfolioRepository] (lost on restart) |
/// | 4   | `SqlitePortfolioRepository` (kept on the device) |
/// | 5+  | `FirestorePortfolioRepository` (sync + offline) |
///
/// Adds, updates and transaction deletes complete once the change is stored
/// on the device, without waiting for a server; a write the server rejects
/// later is reported on [writeErrors].
abstract class PortfolioRepository {
  Stream<List<Holding>> watchHoldings(String uid);

  /// Transactions of all holdings; `pendingSync` marks unsynced writes.
  Stream<List<PortfolioTransaction>> watchTransactions(String uid);

  /// Creates a market holding and returns its id. [title] names a fund or
  /// stock picked through search.
  Future<String> addMarketHolding(String uid, String instrumentId, {String? title});
  Future<String> addDeposit(String uid, DepositHolding d);
  Future<void> updateDeposit(String uid, DepositHolding d);

  /// Deletes a holding together with its transactions.
  Future<void> deleteHolding(String uid, String holdingId);

  /// A fresh id for a transaction about to be added. It is made on the
  /// device, so the caller knows the id without waiting for the write.
  String newTransactionId(String uid);

  /// Stores [t] under its own id (from [newTransactionId]).
  Future<void> addTransaction(String uid, PortfolioTransaction t);
  Future<void> updateTransaction(String uid, PortfolioTransaction t);
  Future<void> deleteTransaction(String uid, String txId);

  /// One event per write that was rejected after it had already completed.
  Stream<Object> get writeErrors;

  /// True if writes are sent to a server after they are stored on the
  /// device, so an offline save waits to be synced (S5's offline note).
  bool get syncsWithServer;

  /// Completes once every write made so far has reached the server; at
  /// once where [syncsWithServer] is false.
  Future<void> synced();

  /// "Hesabı ve tüm verileri sil".
  Future<void> deleteAllUserData(String uid);
}
