import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/asset_type.dart';
import '../../domain/models/holding.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../../domain/services/portfolio_calculator.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';
import '../transaction_form/transaction_form_view_model.dart';

/// "İşlemler" on S3 (US-3.3): the holding's transactions, newest first, in
/// one card. Tapping a row opens it in S5 to edit or delete (US-3.4). The row
/// of [flashTransactionId], just saved in S5, flashes gold once (US-5.6).
class TransactionList extends StatelessWidget {
  const TransactionList({
    super.key,
    required this.holding,
    required this.transactions,
    this.flashTransactionId,
  });

  final MarketHolding holding;
  final List<PortfolioTransaction> transactions;
  final String? flashTransactionId;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _titleGap,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Semantics(
              header: true,
              container: true,
              child: Text('İşlemler', style: ui(15, FontWeight.w600, c.ink)),
            ),
            // Its own node, so it is read after the heading, not before.
            Flexible(
              child: Semantics(
                container: true,
                child: Text(
                  'Düzenlemek için dokunun',
                  style: ui(12, FontWeight.w500, c.inkFaint),
                  // Wraps with large text rather than losing the verb.
                  textAlign: TextAlign.right,
                ),
              ),
            ),
          ],
        ),
        BirikimRowCard(
          children: [
            for (final t in sortedByDate(transactions).reversed)
              _TransactionRow(
                key: ValueKey(t.id),
                holding: holding,
                tx: t,
                flash: t.id == flashTransactionId,
              ),
          ],
        ),
      ],
    );
  }
}

class _TransactionRow extends StatefulWidget {
  const _TransactionRow({super.key, required this.holding, required this.tx, required this.flash});

  final MarketHolding holding;
  final PortfolioTransaction tx;
  final bool flash;

  @override
  State<_TransactionRow> createState() => _TransactionRowState();
}

class _TransactionRowState extends State<_TransactionRow> with TickerProviderStateMixin {
  // Started when the row first appears, which may be a frame or two after
  // S3 opens: the saved transaction arrives through the portfolio stream.
  late final _flash = AnimationController(vsync: this, duration: BirikimMotion.rowFlash);

  /// The pending mark's opacity: fades out over 200 ms once the change has
  /// synced (handoff "Motion": offline → online).
  late final _pending = AnimationController(
    vsync: this,
    duration: BirikimMotion.pendingFade,
    value: widget.tx.pendingSync ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    if (widget.flash) _flash.forward();
  }

  @override
  void didUpdateWidget(_TransactionRow old) {
    super.didUpdateWidget(old);
    if (widget.tx.pendingSync) {
      _pending.value = 1;
    } else if (old.tx.pendingSync) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _pending.value = 0;
      } else {
        _pending.reverse(from: 1);
      }
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    _pending.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _pending, builder: (context, _) => _row(context));

  Widget _row(BuildContext context) {
    final c = context.colors;
    final t = widget.tx;
    final i = widget.holding.instrument;
    final cash = i.type == AssetType.cash;
    final qty = '${f.quantity(t.quantity, maxDecimals: i.maxDecimals)} ${i.unit}';
    final total = PortfolioCalculator.tradeTotal(
      t.side,
      quantity: t.quantity,
      price: t.price,
      fee: t.fee,
    ).total;

    final side = cash ? 'Giriş' : (t.isBuy ? 'Alış' : 'Satış');
    final row = BirikimListRow(
      dense: true,
      leading: _SideChip(label: side, positive: t.isBuy),
      leadingWidth: _SideChip.widthOf(context, side),
      // TL cash is a plain amount: no "× 1,00 ₺", no repeated total.
      title: cash ? qty : '$qty × ${f.price(t.price, decimals: i.priceDecimals)}',
      subtitle: [
        f.date(t.date),
        if (t.fee > 0) 'Komisyon ${f.tl(t.fee)}',
        if (t.note.isNotEmpty) t.note,
      ].join(' · '),
      note: _pending.value > 0 ? 'Senkronizasyon bekliyor' : null,
      noteColor: c.link.withValues(alpha: c.link.a * _pending.value),
      value: cash ? null : f.tl(total),
      tapHint: 'Düzenle',
      onTap: () => Navigator.pushNamed(
        context,
        Routes.transaction,
        arguments: TransactionFormArgs.edit(
          t,
          instrumentId: widget.holding.instrumentId,
          title: widget.holding.title,
        ),
      ),
    );

    if (!widget.flash || MediaQuery.disableAnimationsOf(context)) return row;
    return AnimatedBuilder(
      animation: _flash,
      builder: (_, child) => ColoredBox(
        color: _flashColor.withValues(alpha: _flashColor.a * _flashOpacity(_flash.value)),
        child: child,
      ),
      child: row,
    );
  }
}

/// Full tint for the first 30 % of the flash, then an ease-out fade
/// (prototype `bkflash`). Zero before the flash starts and after it ends.
double _flashOpacity(double t) {
  if (t == 0 || t == 1) return 0;
  if (t <= _flashHold) return 1;
  return 1 - Curves.easeOut.transform((t - _flashHold) / (1 - _flashHold));
}

/// tokens.json `motion.rowFlash`: the dark-theme gold at 28 %, in both themes.
final _flashColor = BirikimColors.dark.gold.withValues(alpha: 0.28);
const _flashHold = 0.3;

/// "Alış" / "Giriş" on `positiveBg`, "Satış" on `negativeBg` (11/700).
class _SideChip extends StatelessWidget {
  const _SideChip({required this.label, required this.positive});

  final String label;
  final bool positive;

  static TextStyle _style(Color color) => ui(11, FontWeight.w700, color);

  /// The width a chip reading [label] takes.
  static double widthOf(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(_style(context.colors.ink)),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = math.max(_chipColumn, painter.width + _chipPad.horizontal);
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // At least the column width; wider with large text, so the label fits.
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: _chipColumn),
      child: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Align(
          alignment: Alignment.topLeft,
          child: Container(
            padding: _chipPad,
            decoration: BoxDecoration(
              color: positive ? c.positiveBg : c.negativeBg,
              borderRadius: BorderRadius.circular(BirikimRadius.chip),
            ),
            child: Text(label, style: _style(positive ? c.positiveInk : c.negativeInk)),
          ),
        ),
      ),
    );
  }
}

// Layout values from the prototype that have no token of their own.
const _titleGap = 8.0;
const _chipColumn = 46.0;
const _chipPad = EdgeInsets.symmetric(horizontal: 7, vertical: 3);
