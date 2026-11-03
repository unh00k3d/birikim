import '../../domain/models/day.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';

/// The design prototype's sample portfolio (docs/design/design-handoff.md,
/// "Sample data in the prototype"). Used to seed the in-memory backend while
/// the screens are built. With [SamplePriceRepository] prices on 21.10.2026 it
/// totals 633.669,38 ₺.
final sampleHoldings = <Holding>[
  const MarketHolding(id: 'h1', instrumentId: 'ceyrek'),
  const MarketHolding(id: 'h2', instrumentId: 'gram'),
  const MarketHolding(id: 'h3', instrumentId: 'USD'),
  const MarketHolding(id: 'h4', instrumentId: 'BTC'),
  DepositHolding(
    id: 'h5',
    bank: 'Akbank',
    principal: 150000,
    ratePct: 42,
    startDate: parseDay('2026-08-15'),
    termDays: 92,
  ),
  const MarketHolding(id: 'h6', instrumentId: 'TRY'),
];

final sampleTransactions = <PortfolioTransaction>[
  _tx('t1', 'h1', '2025-03-12', TxSide.buy, 4, 5650, note: 'Kuyumcu'),
  _tx('t2', 'h1', '2025-11-02', TxSide.buy, 2, 9080),
  _tx('t3', 'h2', '2024-09-15', TxSide.buy, 10, 2950, note: 'Banka'),
  _tx('t4', 'h2', '2026-02-10', TxSide.buy, 5, 5900),
  _tx('t5', 'h3', '2024-06-01', TxSide.buy, 3000, 32.3),
  _tx('t6', 'h3', '2025-08-20', TxSide.buy, 2000, 40.9),
  _tx('t7', 'h3', '2026-05-14', TxSide.sell, 500, 45.2, note: 'Tatil'),
  _tx('t8', 'h4', '2025-01-20', TxSide.buy, 0.015, 3600000, fee: 150, note: 'Borsa'),
  _tx('t9', 'h6', '2026-07-01', TxSide.buy, 25000, 1, note: 'Kenarda'),
];

var _order = 0;
PortfolioTransaction _tx(
  String id,
  String holding,
  String date,
  TxSide side,
  double qty,
  double price, {
  double fee = 0,
  String note = '',
}) => PortfolioTransaction(
  id: id,
  holdingId: holding,
  date: parseDay(date),
  side: side,
  quantity: qty,
  price: price,
  fee: fee,
  note: note,
  createdAt: DateTime.fromMillisecondsSinceEpoch(++_order),
);
