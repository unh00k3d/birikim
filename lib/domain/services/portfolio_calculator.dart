// Pure-Dart implementation of functional spec §8. No Flutter, no I/O, so it
// can be unit-tested in isolation (test/portfolio_calculator_test.dart).
import 'dart:math' as math;

import '../models/asset_type.dart';
import '../models/day.dart';
import '../models/display_unit.dart';
import '../models/holding.dart';
import '../models/portfolio_transaction.dart';
import '../models/tufe_series.dart';

const _eps = 1e-9;

/// A dated money flow into (+) or out of (−) the portfolio, in ₺.
class CashFlow {
  const CashFlow(this.date, this.amount);
  final DateTime date;
  final double amount;
}

/// Everything derived for one holding at a point in time.
class HoldingResult {
  const HoldingResult({
    required this.quantity,
    required this.averageCost,
    required this.price,
    required this.value,
    required this.costBasis,
    required this.realised,
    required this.flows,
    this.sold = false,
    this.deposit,
  });

  final double quantity;

  /// Weighted average cost per unit, ₺.
  final double averageCost;

  /// Current unit price, ₺. Null when no price is known.
  final double? price;

  /// Current value, ₺. Null when no price is known.
  final double? value;

  /// Cost of the quantity still held, ₺.
  final double costBasis;

  /// Realised gain/loss from sells, ₺.
  final double realised;

  /// Whether any sell counted. A sale at exactly the average cost leaves
  /// [realised] at 0, so this, not `realised != 0`, says there were sales.
  final bool sold;

  /// Cash flows of this holding, for net-invested and real-return maths.
  final List<CashFlow> flows;

  /// Only for deposits.
  final DepositResult? deposit;

  double? get unrealised => value == null ? null : value! - costBasis;
  double? get unrealisedPct =>
      unrealised == null || costBasis <= 0 ? null : unrealised! / costBasis;
  double get netInvested => flows.fold(0, (s, f) => s + f.amount);
}

class DepositResult {
  const DepositResult({
    required this.accrued,
    required this.maturityDate,
    required this.matured,
    required this.daysLeft,
    required this.valueAtMaturity,
    required this.progress,
  });

  final double accrued;
  final DateTime maturityDate;
  final bool matured;
  final int daysLeft;
  final double valueAtMaturity;

  /// 0..1 toward maturity.
  final double progress;
}

/// Deposit terms worked out before saving (S4 deposit form summary).
typedef DepositQuote = ({DateTime maturityDate, double valueAtMaturity, double interest});

/// Portfolio-level totals (dashboard hero + gain card + allocation).
class PortfolioSummary {
  const PortfolioSummary({
    required this.totalValue,
    required this.netInvested,
    required this.realNetInvested,
    required this.allocation,
    required this.missingPrices,
  });

  /// ₺. Holdings without a price are excluded and listed in [missingPrices].
  final double totalValue;
  final double netInvested;

  /// Net invested restated into the latest TÜFE month. Null = unavailable.
  final double? realNetInvested;
  final Map<AssetType, double> allocation;
  final Set<String> missingPrices;

  double get nominalGain => totalValue - netInvested;
  double? get nominalPct => netInvested > 0 ? nominalGain / netInvested : null;
  double? get realGain => realNetInvested == null ? null : totalValue - realNetInvested!;
  double? get realPct =>
      realGain == null || realNetInvested! <= 0 ? null : realGain! / realNetInvested!;

  /// Share of the total per asset type, in [AssetType] order; types with no
  /// value are left out (spec S2 item 5).
  List<AllocationSlice> get allocationSlices => [
    for (final t in AssetType.values)
      if ((allocation[t] ?? 0) > 0 && totalValue > 0)
        AllocationSlice(t, allocation[t]!, allocation[t]! / totalValue),
  ];

  /// How much of the nominal gain inflation ate: nominal − real, never below
  /// zero. Null when the real gain is unavailable.
  double? get inflationErosion =>
      realGain == null ? null : math.max(0, nominalGain - realGain!).toDouble();

  /// Fill widths (0..1) of the gain card's comparison bar: each return
  /// relative to the larger of the two in absolute terms; losses fill nothing.
  ({double nominal, double real}) get gainBar {
    final n = nominalPct ?? 0, r = realPct ?? 0;
    final scale = math.max(math.max(n.abs(), r.abs()), _minBarScale);
    return (nominal: math.max(0, n) / scale, real: math.max(0, r) / scale);
  }
}

/// One asset type's part of the portfolio (dashboard "Dağılım").
class AllocationSlice {
  const AllocationSlice(this.type, this.value, this.share);

  final AssetType type;

  /// ₺
  final double value;

  /// 0..1 of the priced total.
  final double share;
}

/// Floor of the gain bar scale (1 %), so tiny returns don't fill the bar.
const _minBarScale = 0.01;

class PortfolioCalculator {
  const PortfolioCalculator._();

  /// §8.1 + §8.2 for a market holding, as of [asOf] (transactions after it are
  /// ignored). [price] is the ₺ unit price on that day, or null if unknown.
  static HoldingResult evaluateMarket(
    Iterable<PortfolioTransaction> txs, {
    required double? price,
    DateTime? asOf,
  }) {
    var qty = 0.0, avg = 0.0, realised = 0.0, sold = false;
    final flows = <CashFlow>[];
    for (final t in sortedByDate(txs)) {
      if (asOf != null && t.date.isAfter(dayOnly(asOf))) continue;
      if (t.isBuy) {
        avg = (qty * avg + t.quantity * t.price + t.fee) / (qty + t.quantity);
        qty += t.quantity;
      } else {
        qty -= t.quantity;
        sold = true;
        realised += t.quantity * (t.price - avg) - t.fee;
      }
      flows.add(CashFlow(t.date, t.cashFlow));
    }
    if (qty.abs() < _eps) qty = 0;
    return HoldingResult(
      quantity: qty,
      averageCost: avg,
      price: price,
      value: price == null ? null : qty * price,
      costBasis: qty * avg,
      realised: realised,
      sold: sold,
      flows: flows,
    );
  }

  /// §8.4 — simple gross interest, accruing until maturity.
  static HoldingResult evaluateDeposit(DepositHolding d, DateTime asOf) {
    final today = dayOnly(asOf);
    if (today.isBefore(d.startDate)) {
      return const HoldingResult(
        quantity: 0,
        averageCost: 0,
        price: null,
        value: 0,
        costBasis: 0,
        realised: 0,
        flows: [],
      );
    }
    final days = math.min(daysBetween(d.startDate, today), d.termDays);
    final accrued = d.principal * d.ratePct / 100 * days / 365;
    return HoldingResult(
      quantity: d.principal,
      averageCost: 1,
      price: null,
      value: d.principal + accrued,
      costBasis: d.principal,
      realised: 0,
      flows: [CashFlow(d.startDate, d.principal)],
      deposit: DepositResult(
        accrued: accrued,
        maturityDate: d.maturityDate,
        matured: days >= d.termDays,
        daysLeft: math.max(0, d.termDays - daysBetween(d.startDate, today)),
        valueAtMaturity: depositValueAtMaturity(d.principal, d.ratePct, d.termDays),
        progress: d.termDays == 0 ? 1 : days / d.termDays,
      ),
    );
  }

  /// §8.4 — value of a deposit at maturity: principal plus simple gross
  /// interest over the whole term.
  static double depositValueAtMaturity(double principal, double ratePct, int termDays) =>
      principal * (1 + ratePct / 100 * termDays / 365);

  /// The day a deposit started on [startDate] for [termDays] matures.
  static DateTime depositMaturity(DateTime startDate, int termDays) =>
      dayOnly(startDate).add(Duration(days: termDays));

  /// Live summary of the deposit form (S4): maturity date, value at maturity
  /// and the gross interest earned over the term.
  static DepositQuote quoteDeposit({
    required double principal,
    required double ratePct,
    required DateTime startDate,
    required int termDays,
  }) {
    final atMaturity = depositValueAtMaturity(principal, ratePct, termDays);
    return (
      maturityDate: depositMaturity(startDate, termDays),
      valueAtMaturity: atMaturity,
      interest: atMaturity - principal,
    );
  }

  /// Evaluates any holding. [txs] are the holding's own transactions,
  /// [priceOf] returns a ₺ unit price for an instrument id (or null).
  static HoldingResult evaluate(
    Holding h,
    Iterable<PortfolioTransaction> txs,
    double? Function(String instrumentId) priceOf,
    DateTime asOf,
  ) => switch (h) {
    DepositHolding() => evaluateDeposit(h, asOf),
    MarketHolding() => evaluateMarket(txs, price: priceOf(h.instrumentId), asOf: asOf),
  };

  /// §8.3 — Σ amount × TÜFE(latest) / TÜFE(month of flow). Null if any flow
  /// predates the series.
  static double? restate(Iterable<CashFlow> flows, TufeSeries tufe) {
    var sum = 0.0;
    for (final f in flows) {
      final k = tufe.deflator(f.date);
      if (k == null) return null;
      sum += f.amount * k;
    }
    return sum;
  }

  /// Real gain of one holding: value − restated net flows of that holding.
  static double? realGain(HoldingResult r, TufeSeries tufe) {
    final restated = restate(r.flows, tufe);
    return restated == null || r.value == null ? null : r.value! - restated;
  }

  /// Dashboard totals from already-evaluated holdings.
  static PortfolioSummary summarize(Map<Holding, HoldingResult> results, TufeSeries tufe) {
    var total = 0.0, net = 0.0;
    final allFlows = <CashFlow>[];
    final allocation = <AssetType, double>{};
    final missing = <String>{};
    results.forEach((h, r) {
      // An unpriced holding is left out of the cost as well as the value,
      // so a failed price can't show up as a loss.
      if (r.value == null) {
        missing.add(h.id);
        return;
      }
      net += r.netInvested;
      allFlows.addAll(r.flows);
      total += r.value!;
      allocation[h.type] = (allocation[h.type] ?? 0) + r.value!;
    });
    return PortfolioSummary(
      totalValue: total,
      netInvested: net,
      realNetInvested: allFlows.isEmpty ? null : restate(allFlows, tufe),
      allocation: allocation,
      missingPrices: missing,
    );
  }

  /// §8.5 — convert a ₺ amount to the display unit using that moment's rates.
  static double? convert(
    double? valueTry,
    DisplayUnit unit, {
    required double? usdTry,
    required double? gramGoldTry,
  }) {
    if (valueTry == null) return null;
    return switch (unit) {
      DisplayUnit.tryLira => valueTry,
      DisplayUnit.usd => usdTry == null || usdTry == 0 ? null : valueTry / usdTry,
      DisplayUnit.gramGold =>
        gramGoldTry == null || gramGoldTry == 0 ? null : valueTry / gramGoldTry,
    };
  }

  /// True if the running quantity never goes negative (spec S3/S5 rules).
  static bool quantityNeverNegative(Iterable<PortfolioTransaction> txs) {
    var q = 0.0;
    for (final t in sortedByDate(txs)) {
      q += t.isBuy ? t.quantity : -t.quantity;
      if (q < -_eps) return false;
    }
    return true;
  }

  /// S5 summary for a trade not yet saved: Tutar = [quantity] × [price], and
  /// Toplam with the [fee] added to a buy or deducted from a sell (spec §5 S5).
  static ({double amount, double total}) tradeTotal(
    TxSide side, {
    required double quantity,
    required double price,
    double fee = 0,
  }) {
    final amount = quantity * price;
    return (amount: amount, total: side == TxSide.buy ? amount + fee : amount - fee);
  }

  /// S5 sell preview, "Gerçekleşecek kâr/zarar": what selling [quantity] at
  /// [price] on [date] would realise against the average cost of the
  /// holding's other transactions [txs] up to that day, less the [fee]
  /// (§8.1). Null when nothing is held then or the sale is larger than what
  /// is held.
  static double? realisedOnSell(
    Iterable<PortfolioTransaction> txs, {
    required DateTime date,
    required double quantity,
    required double price,
    double fee = 0,
  }) {
    final before = evaluateMarket(txs, price: null, asOf: date);
    if (before.quantity <= 0 || quantity > before.quantity + _eps) return null;
    return quantity * (price - before.averageCost) - fee;
  }

  /// Quantity held on [date], counting only transactions on or before it.
  static double quantityOn(Iterable<PortfolioTransaction> txs, DateTime date) =>
      evaluateMarket(txs, price: null, asOf: date).quantity;
}
