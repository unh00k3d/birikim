/// Named routes. S2 (dashboard) is the root; everything else is pushed on top
/// (handoff "Interactions & behaviour › Navigation").
class Routes {
  static const dashboard = '/'; // S2 (AuthGate shows S1 when signed out)
  static const holding = '/holding'; // S3 — args: holdingId (String) or HoldingDetailArgs
  static const addHolding = '/add'; // S4
  static const depositForm = '/deposit'; // S4 deposit form — args: DepositHolding? (edit)
  static const transaction = '/transaction'; // S5 — args: TransactionFormArgs
  static const settings = '/settings'; // S6
}
