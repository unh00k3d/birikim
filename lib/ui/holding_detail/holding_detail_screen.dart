import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/chart_range.dart';
import '../../domain/models/instrument.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_toast.dart';
import '../shared/birikim_top_bar.dart';
import '../shared/confirm_sheet.dart';
import '../shared/gain_text.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import '../transaction_form/transaction_form_view_model.dart';
import 'price_history_card.dart';
import 'transaction_list.dart';

/// Arguments for the S3 route when there is more to say than the holding
/// id: S5 passes the transaction it just saved, so its row flashes.
class HoldingDetailArgs {
  const HoldingDetailArgs(this.holdingId, {this.flashTransactionId});

  final String holdingId;
  final String? flashTransactionId;
}

/// S3 — Holding detail (design handoff "S3"). Market holdings: the header
/// with the value in the display unit, the stats grid, the transactions and
/// the sticky "Alış ekle" / "Satış ekle" bar. Deposits: the header, progress
/// toward maturity, the terms and "Mevduat koşullarını düzenle". Both end
/// with "Varlığı sil". Every
/// figure comes from [PortfolioViewModel] (spec §8).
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
    if (h == null || r == null) {
      // "Varlığı sil" leaves this page before deleting; keep it plain on the
      // way out. Otherwise the holding was deleted on another device.
      final leaving = !(ModalRoute.of(context)?.isActive ?? true);
      return h != null || leaving ? const Scaffold(body: SizedBox()) : const _Missing();
    }
    final txs = vm.transactionsOf(holdingId);
    // TL cash is added from S4 and deposits have no trades, so neither has
    // the buy/sell bar (handoff S3).
    final tradeBar = h is MarketHolding && h.type != AssetType.cash ? _TradeBar(holding: h) : null;

    final content = switch (h) {
      MarketHolding() => [
        _MarketHeader(holding: h, result: r, unit: unit),
        _MarketStats(holding: h, result: r, unit: unit),
        // Not for TL cash, nor without stored prices (e.g. sample prices).
        if (h.type != AssetType.cash && vm.priceSeries(h, ChartRange.all).canDraw)
          PriceHistoryCard(holding: h, seriesOf: (range) => vm.priceSeries(h, range)),
        if (txs.isNotEmpty)
          TransactionList(holding: h, transactions: txs, flashTransactionId: flashTransactionId),
        _DeleteButton(holding: h),
      ],
      DepositHolding() => [
        _DepositHeader(deposit: h, result: r, unit: unit),
        _MaturityProgress(deposit: h, result: r),
        _DepositStats(deposit: h, result: r, unit: unit),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BirikimSpace.gridGap,
          children: [
            BirikimButton.secondary(
              label: 'Mevduat koşullarını düzenle',
              fontSize: _barFont,
              height: _actionHeight,
              onPressed: () => Navigator.pushNamed(context, Routes.depositForm, arguments: h),
            ),
            _DeleteButton(holding: h),
          ],
        ),
      ],
    };

    return Scaffold(
      appBar: BirikimTopBar(
        title: h.type.label,
        caption: unitCaption(unit),
        captionSemanticsLabel: '',
      ),
      // The list runs under the bar's fade; the Scaffold measures the bar
      // (taller with large text or a gesture bar) and reports it as padding.
      extendBody: true,
      bottomNavigationBar: tradeBar,
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(
            BirikimSpace.screenX,
            _top,
            BirikimSpace.screenX,
            tradeBar == null ? _bottom : MediaQuery.paddingOf(context).bottom + _barClearance,
          ),
          children: _gapped(content),
        ),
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
    final failedAt = vm.lastPriceAt(holding);

    return _Header(
      alert: !vm.priceFailed(holding)
          ? null
          : failedAt == null
          ? 'Güncel fiyat alınamadı.'
          : 'Güncel fiyat alınamadı. ${f.dateTime(failedAt)} tarihli son fiyat kullanılıyor.',
      name: holding.displayName,
      // Funds and stocks are named by code; their full name goes above the quantity.
      subtitle: [
        ?i.title,
        '${f.quantity(r.quantity, maxDecimals: i.maxDecimals)} ${i.unit} elde',
      ].join('\n'),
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
    this.alert,
  });

  final String name, subtitle, value;
  final Widget gainLine;

  /// The red box under the gain line when the live price failed (US-2.4).
  final String? alert;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _headerGap,
      children: [
        Semantics(
          header: true,
          container: true,
          child: Text(name, style: display(30, c.ink, height: 1.1)),
        ),
        // Its own node, read after the name; left loose, the figures became
        // the label of the enclosing node and were read before the heading.
        Semantics(
          container: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _headerGap,
            children: [
              Text(subtitle, style: ui(14, FontWeight.w500, c.inkMuted)),
              Padding(
                padding: const EdgeInsets.only(top: _headerGap),
                // Shrinks rather than breaking the figure with large text.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: display(40, c.ink, height: 1.1, ls: -0.02)),
                ),
              ),
              gainLine,
              if (alert != null)
                Container(
                  width: double.infinity,
                  padding: _alertPad,
                  decoration: BoxDecoration(
                    color: c.negativeBg,
                    borderRadius: BorderRadius.circular(_alertRadius),
                  ),
                  child: Text(alert!, style: ui(13, FontWeight.w500, c.negativeInk)),
                ),
            ],
          ),
        ),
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
    final sold = r.sold;
    final i = holding.instrument;
    // A failed live price falls back to the last known one; date it by
    // when that was fetched, not by this refresh (handoff S3, screen 35).
    final asOf =
        (vm.priceFailed(holding) ? vm.lastPriceAt(holding) : null) ?? vm.priceSnapshot.asOf;

    return BirikimStatGrid(
      stats: [
        BirikimStat(
          label: 'Birim fiyat',
          value: r.price == null ? '—' : f.price(r.price!, decimals: i.priceDecimals),
          note: r.price == null
              ? null
              : listedPriceNote(i, vm.priceSnapshot.priceDays[i.id]) ?? priceTimeNote(asOf),
        ),
        BirikimStat(
          label: 'Ortalama maliyet',
          value: f.price(r.averageCost, decimals: i.priceDecimals),
        ),
        BirikimStat(
          label: 'Toplam yatırılan',
          value: f.tl(r.costBasis),
          note: 'Eldeki miktarın maliyeti',
        ),
        BirikimStat(
          label: 'Gerçekleşmemiş',
          value: f.signedMoney(vm.toUnit(r.unrealised, unit), unit),
          valueColor: c.gain(r.unrealised),
          note: f.pct(r.unrealisedPct, signOf: r.unrealised),
        ),
        BirikimStat(
          label: 'Gerçekleşen',
          value: sold ? f.signedMoney(vm.toUnit(r.realised, unit), unit) : '—',
          // No sales: "Satış yok" says it; the "—" is not "hesaplanamadı".
          valueSemantics: sold ? null : '',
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

/// Funds and stocks: the day their price is for, "21.11.2026 fiyatı" or
/// "21.11.2026 kapanışı", since it is not today's. Null for other types or
/// an unknown day.
String? listedPriceNote(Instrument i, DateTime? day) {
  if (day == null) return null;
  return switch (i.type) {
    AssetType.fund => '${f.date(day)} fiyatı',
    AssetType.stock => '${f.date(day)} kapanışı',
    _ => null,
  };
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

/// "{Bank} vadeli mevduat", the principal and gross rate, the current value
/// and the interest accrued so far (handoff S3 "Deposit variant").
class _DepositHeader extends StatelessWidget {
  const _DepositHeader({required this.deposit, required this.result, required this.unit});

  final DepositHolding deposit;
  final HoldingResult result;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final d = deposit;
    return _Header(
      // Not displayName ("Akbank mevduat"), which S2 uses.
      name: '${d.bank} vadeli mevduat',
      subtitle: 'Anapara ${f.tl(d.principal)} · ${f.rate(d.ratePct)} brüt',
      value: f.money(vm.toUnit(result.value, unit), unit),
      gainLine: GainText(
        prefix: 'Birikmiş faiz ',
        amount: vm.toUnit(result.deposit?.accrued ?? 0, unit),
        percent: result.unrealisedPct,
        unit: unit,
        size: 14,
      ),
    );
  }
}

/// "Vadeye ilerleme": a gold bar toward maturity, the days left or
/// "Vadesi doldu" in `negative`, and the start and maturity dates.
class _MaturityProgress extends StatelessWidget {
  const _MaturityProgress({required this.deposit, required this.result});

  final DepositHolding deposit;
  final HoldingResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final d = result.deposit;
    final matured = d?.matured ?? false;
    final label = ui(14, FontWeight.w600, c.ink);
    final dates = ui(12, FontWeight.w500, c.inkMuted);
    final progress = (d?.progress ?? 0).clamp(0.0, 1.0);
    final start = f.date(deposit.startDate), end = f.date(deposit.maturityDate);

    return BirikimCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _progressGap,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  container: true,
                  // Wraps with large text; an ellipsis would cut the word.
                  child: Text('Vadeye ilerleme', style: label),
                ),
              ),
              // Its own node, so it is read after the heading, not before.
              if (d != null)
                Semantics(
                  container: true,
                  child: Text(
                    matured ? 'Vadesi doldu' : '${f.n0(d.daysLeft)} gün kaldı',
                    style: label.copyWith(color: matured ? c.negative : c.ink),
                  ),
                ),
            ],
          ),
          // The bar and the dates under it are read as one progress value.
          Semantics(
            container: true,
            label: 'Vadeye ilerleme',
            value: '%${f.n0(progress * 100)}, $start – $end',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _progressGap,
              children: [
                Container(
                  height: _barHeight,
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: c.track,
                    borderRadius: BorderRadius.circular(_barHeight / 2),
                  ),
                  child: FractionallySizedBox(
                    widthFactor: progress,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.gold,
                        borderRadius: BorderRadius.circular(_barHeight / 2),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(start, style: dates),
                    Text(end, style: dates),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The deposit's terms and values: money in lira except the current value,
/// the value at maturity and the real gain, which follow the display unit
/// (prototype S3).
class _DepositStats extends StatelessWidget {
  const _DepositStats({required this.deposit, required this.result, required this.unit});

  final DepositHolding deposit;
  final HoldingResult result;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PortfolioViewModel>();
    final c = context.colors;
    final h = deposit;
    final d = result.deposit;
    final atMaturity = d?.valueAtMaturity;

    return BirikimStatGrid(
      stats: [
        BirikimStat(label: 'Anapara', value: f.tl(h.principal)),
        BirikimStat(label: 'Yıllık faiz', value: '${f.rate(h.ratePct)} brüt'),
        BirikimStat(label: 'Başlangıç', value: f.date(h.startDate)),
        BirikimStat(label: 'Vade', value: '${f.n0(h.termDays)} gün'),
        BirikimStat(label: 'Vade sonu', value: f.date(h.maturityDate)),
        BirikimStat(label: 'Birikmiş faiz', value: f.tl(d?.accrued ?? 0), valueColor: c.positive),
        BirikimStat(label: 'Güncel değer', value: f.money(vm.toUnit(result.value, unit), unit)),
        BirikimStat(label: 'Vade sonu değeri', value: f.money(vm.toUnit(atMaturity, unit), unit)),
        realGainStat(context, vm, h.id, unit, note: 'Brüt faiz, stopaj hariç'),
      ],
    );
  }
}

/// "Varlığı sil" (US-3.7): asks in the confirm sheet, then goes back to the
/// dashboard with a toast and deletes the holding with its transactions.
class _DeleteButton extends StatelessWidget {
  const _DeleteButton({required this.holding});

  final Holding holding;

  /// The sheet's body (prototype copy; a holding with no transactions left
  /// gets a shorter line).
  String _body(int txCount) => switch (holding) {
    DepositHolding() => 'Bu mevduat portföyünüzden kaldırılır.',
    _ when txCount == 0 =>
      '“${holding.displayName}” portföyünüzden kaldırılır. '
          'Bu işlem geri alınamaz.',
    _ =>
      '“${holding.displayName}” ve ona ait ${f.n0(txCount)} işlemin tamamı silinir. '
          'Bu işlem geri alınamaz.',
  };

  Future<void> _delete(BuildContext context) async {
    final vm = context.read<PortfolioViewModel>();
    final confirmed = await showConfirmSheet(
      context,
      title: 'Varlık silinsin mi?',
      body: _body(vm.transactionsOf(holding.id).length),
      confirmLabel: 'Varlığı sil',
    );
    if (!confirmed || !context.mounted) return;
    // Leave S3 first, so it never shows the holding gone.
    showBirikimToast(context, 'Varlık silindi.');
    Navigator.popUntil(context, (r) => r.isFirst);
    vm.deleteHolding(holding.id);
  }

  @override
  Widget build(BuildContext context) => BirikimButton.textDanger(
    label: 'Varlığı sil',
    fontSize: _barFont,
    height: _actionHeight,
    onPressed: () => _delete(context),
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
      title: holding.title,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Stack(
      children: [
        // Only the buttons take taps; the fade lets them through to the list.
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [c.bg.withValues(alpha: 0), c.bg],
                  stops: const [0, _fadeStop],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: _barPad,
            // Equal heights when large text breaks one label onto two lines.
            child: IntrinsicHeight(
              child: Row(
                spacing: BirikimSpace.gridGap,
                crossAxisAlignment: CrossAxisAlignment.stretch,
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
        ),
      ],
    );
  }
}

/// S3 for a holding that no longer exists (deleted on another device): a
/// way back and a short note instead of a blank page.
class _Missing extends StatelessWidget {
  const _Missing();

  @override
  Widget build(BuildContext context) => Scaffold(
    // A real title: it is the heading and the name TalkBack reads for the page.
    appBar: const BirikimTopBar(title: 'Varlık bulunamadı'),
    body: Padding(
      padding: const EdgeInsets.fromLTRB(BirikimSpace.screenX, _top, BirikimSpace.screenX, 0),
      child: Text(
        'Bu varlık artık portföyünüzde yok.',
        style: ui(15, FontWeight.w500, context.colors.inkMuted),
      ),
    ),
  );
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

/// Space between the last block and the top of the trade bar, which is
/// 86 dp at normal text size (110 in all).
const _barClearance = 24.0;
const _headerGap = 6.0;
const _alertPad = EdgeInsets.symmetric(horizontal: 12, vertical: 10);
const _alertRadius = 10.0;
const _fadeStop = 0.3;
const _barFont = 15.0;
const _actionHeight = 50.0;
const _progressGap = 10.0;
const _barHeight = 10.0;
const _barPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 12, BirikimSpace.screenX, 20);
