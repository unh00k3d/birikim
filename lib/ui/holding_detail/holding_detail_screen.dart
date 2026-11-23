import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_top_bar.dart';
import '../shared/gain_text.dart';
import '../shared/placeholder_screen.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';
import 'transaction_list.dart';

/// Arguments for the S3 route when there is more to say than the holding
/// id: S5 passes the transaction it just saved, so its row flashes.
class HoldingDetailArgs {
  const HoldingDetailArgs(this.holdingId, {this.flashTransactionId});

  final String holdingId;
  final String? flashTransactionId;
}

/// S3 — Holding detail (design handoff "S3"): the header with the value in
/// the display unit, the stats grid, the transactions and the sticky "Alış
/// ekle" / "Satış ekle" bar. Every figure comes from [PortfolioViewModel]
/// (spec §8).
class HoldingDetailScreen extends StatelessWidget {
  const HoldingDetailScreen({super.key, required this.holdingId, this.flashTransactionId});

  /// Builds S3 from its route argument: a holding id or [HoldingDetailArgs].
  factory HoldingDetailScreen.fromArgs(Object? args) => switch (args) {
    HoldingDetailArgs a => HoldingDetailScreen(
      holdingId: a.holdingId,
      flashTransactionId: a.flashTransactionId,
    ),
    _ => HoldingDetailScreen(holdingId: args! as String),
  };

  final String holdingId;

  /// The transaction just saved in S5; its row flashes gold once.
  final String? flashTransactionId;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final unit = context.watch<PreferencesViewModel>().unit;
    final h = vm.holdingById(holdingId);
    final r = vm.results[holdingId];
    if (h == null || r == null) return const Scaffold(body: SizedBox()); // deleted
    if (h is DepositHolding) {
      // TODO(US-3.5): deposit variant.
      return PlaceholderScreen(
        title: 'S3 · ${h.displayName}',
        stories: const ['US-3.5', 'US-3.6'],
        screenshots: const ['07-S3-detail-deposit.png'],
        children: [
          OutlinedButton(
            onPressed: () => Navigator.pushNamed(context, Routes.depositForm, arguments: h),
            child: const Text('Mevduat koşullarını düzenle'),
          ),
        ],
      );
    }
    final market = h as MarketHolding;
    // TL cash is added from S4, so it has no buy/sell bar (handoff S3).
    final hasTradeBar = market.type != AssetType.cash;
    final txs = vm.transactionsOf(holdingId);

    return Scaffold(
      appBar: BirikimTopBar(title: h.type.label, caption: unitCaption(unit)),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(
              BirikimSpace.screenX,
              _top,
              BirikimSpace.screenX,
              _bottom,
            ),
            children: _gapped([
              _MarketHeader(holding: market, result: r, unit: unit),
              _MarketStats(holding: market, result: r, unit: unit),
              // TODO(US-3.2): the price history card goes here (stage 6, if time).
              if (txs.isNotEmpty)
                TransactionList(
                  holding: market,
                  transactions: txs,
                  flashTransactionId: flashTransactionId,
                ),
            ]),
          ),
          if (hasTradeBar)
            Positioned(left: 0, right: 0, bottom: 0, child: _TradeBar(holding: market)),
        ],
      ),
    );
  }
}

/// Top bar caption: the display unit, "gr altın" for gram gold (prototype).
String unitCaption(DisplayUnit unit) => unit == DisplayUnit.gramGold ? 'gr altın' : unit.symbol;

/// Name, "{qty} {unit} elde", the value in the display unit and the
/// unrealised line; "Pozisyon kapandı" once everything is sold.
class _MarketHeader extends StatelessWidget {
  const _MarketHeader({required this.holding, required this.result, required this.unit});

  final MarketHolding holding;
  final HoldingResult result;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final c = context.colors;
    final r = result;
    final i = holding.instrument;
    final closed = r.quantity == 0;

    return _Header(
      name: holding.displayName,
      subtitle: '${f.quantity(r.quantity, maxDecimals: i.maxDecimals)} ${i.unit} elde',
      value: f.money(vm.toUnit(r.value, unit), unit),
      gainLine: closed
          ? Text('Pozisyon kapandı', style: ui(14, FontWeight.w600, c.gain(r.realised)))
          : GainText(
              prefix: 'Gerçekleşmemiş ',
              amount: vm.toUnit(r.unrealised, unit),
              percent: r.unrealisedPct,
              unit: unit,
              size: 14,
            ),
    );
  }
}

/// The header block shared by the market and deposit variants.
class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.subtitle,
    required this.value,
    required this.gainLine,
  });

  final String name, subtitle, value;
  final Widget gainLine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _headerGap,
      children: [
        Text(name, style: display(30, c.ink, height: 1.1)),
        Text(subtitle, style: ui(14, FontWeight.w500, c.inkMuted)),
        Padding(
          padding: const EdgeInsets.only(top: _headerGap),
          child: Text(value, style: display(40, c.ink, height: 1.1, ls: -0.02)),
        ),
        gainLine,
        // TODO(US-2.4): the red "Güncel fiyat alınamadı…" box goes here (stage 2).
      ],
    );
  }
}

/// Birim fiyat, Ortalama maliyet and Toplam yatırılan stay in ₺; the gains
/// follow the display unit (prototype S3).
class _MarketStats extends StatelessWidget {
  const _MarketStats({required this.holding, required this.result, required this.unit});

  final MarketHolding holding;
  final HoldingResult result;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final c = context.colors;
    final r = result;
    final sold = r.realised != 0;
    final asOf = vm.priceSnapshot.asOf;

    return BirikimStatGrid(
      stats: [
        BirikimStat(
          label: 'Birim fiyat',
          value: r.price == null ? '—' : f.tl(r.price!),
          note: r.price == null ? null : priceTimeNote(asOf),
        ),
        BirikimStat(label: 'Ortalama maliyet', value: f.tl(r.averageCost)),
        BirikimStat(
          label: 'Toplam yatırılan',
          value: f.tl(r.costBasis),
          note: 'Eldeki miktarın maliyeti',
        ),
        BirikimStat(
          label: 'Gerçekleşmemiş',
          value: f.signedMoney(vm.toUnit(r.unrealised, unit), unit),
          valueColor: c.gain(r.unrealised),
          note: f.pct(r.unrealisedPct),
        ),
        BirikimStat(
          label: 'Gerçekleşen',
          value: sold ? f.signedMoney(vm.toUnit(r.realised, unit), unit) : '—',
          valueColor: sold ? c.gain(r.realised) : null,
          note: sold ? 'Geçmiş satışlardan' : 'Satış yok',
        ),
        realGainStat(context, vm, holding.id, unit, note: 'TÜFE ${_tufeMonth(vm)} ile'),
      ],
    );
  }
}

String _tufeMonth(PortfolioViewModel vm) {
  final m = vm.tufe.latestMonth;
  return m == null ? '' : f.monthName(m);
}

/// "Bugün 14:02" for a snapshot from today, else its date and time.
String priceTimeNote(DateTime asOf) {
  final now = DateTime.now();
  final today = asOf.year == now.year && asOf.month == now.month && asOf.day == now.day;
  return today ? 'Bugün ${f.time(asOf)}' : f.dateTime(asOf);
}

/// The tinted "Reel getiri" cell: the real gain in the display unit with
/// [note], or "Hesaplanamıyor" and the reason.
BirikimStat realGainStat(
  BuildContext context,
  PortfolioViewModel vm,
  String holdingId,
  DisplayUnit unit, {
  required String note,
}) {
  final real = vm.realGainOf(holdingId);
  final priced = vm.results[holdingId]?.value != null;
  return BirikimStat(
    label: 'Reel getiri',
    value: real == null ? unavailableLabel : f.signedMoney(vm.toUnit(real, unit), unit),
    valueColor: context.colors.gain(real),
    note: real != null ? note : (priced ? realUnavailableReason(vm.tufe) : null),
    highlighted: true,
  );
}

/// Sticky "Alış ekle" / "Satış ekle" over a fade into the paper colour.
class _TradeBar extends StatelessWidget {
  const _TradeBar({required this.holding});

  final MarketHolding holding;

  void _open(BuildContext context, TxSide side) => Navigator.pushNamed(
    context,
    Routes.transaction,
    arguments: TransactionFormArgs(
      instrumentId: holding.instrumentId,
      holdingId: holding.id,
      side: side,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c.bg.withValues(alpha: 0), c.bg],
          stops: const [0, _fadeStop],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: _barPad,
          child: Row(
            spacing: BirikimSpace.gridGap,
            children: [
              Expanded(
                child: BirikimButton(
                  label: 'Alış ekle',
                  fontSize: _barFont,
                  onPressed: () => _open(context, TxSide.buy),
                ),
              ),
              Expanded(
                child: BirikimButton.outline(
                  label: 'Satış ekle',
                  fontSize: _barFont,
                  onPressed: () => _open(context, TxSide.sell),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Puts the S3 stack gap between [children].
List<Widget> _gapped(List<Widget> children) => [
  for (var i = 0; i < children.length; i++) ...[
    if (i > 0) const SizedBox(height: BirikimSpace.stack),
    children[i],
  ],
];

// Layout values from the prototype that have no token of their own: scroll
// padding (4 on top, 110 below so the last block clears the sticky bar), the
// header's 6 dp gaps and the bar's fade, which reaches solid paper at 30 %.
const _top = 4.0;
const _bottom = 110.0;
const _headerGap = 6.0;
const _fadeStop = 0.3;
const _barFont = 15.0;
const _barPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 12, BirikimSpace.screenX, 20);
