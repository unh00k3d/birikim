import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/day.dart';
import '../../domain/models/display_unit.dart';
import '../../domain/models/portfolio_transaction.dart';
import '../holding_detail/holding_detail_screen.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_input.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_segmented.dart';
import '../shared/birikim_toast.dart';
import '../shared/confirm_sheet.dart';
import '../shared/hit_slop.dart';
import '../shared/text_scale.dart';
import '../shared/birikim_top_bar.dart';
import 'transaction_form_view_model.dart';

/// S5 — Add / edit transaction (design handoff "S5"): Alış | Satış, the
/// read-only instrument, date, quantity and price, fee and note, a live
/// summary and a pinned "Kaydet". TL cash has a single "Tutar (₺)" field.
class TransactionFormScreen extends StatefulWidget {
  const TransactionFormScreen({super.key});

  @override
  State<TransactionFormScreen> createState() => _TransactionFormScreenState();
}

class _TransactionFormScreenState extends State<TransactionFormScreen> {
  late final TransactionFormViewModel _vm = context.read<TransactionFormViewModel>();
  late final _quantity = TextEditingController(text: _vm.quantityText);
  late final _price = TextEditingController(text: _vm.priceText);
  late final _fee = TextEditingController(text: _vm.feeText);
  late final _note = TextEditingController(text: _vm.note);

  /// Each markable field, to scroll the one an error is about into view.
  final _fieldKeys = {for (final f in TxField.values) f: GlobalKey()};

  @override
  void initState() {
    super.initState();
    _vm.addListener(_followPrice);
  }

  /// An untouched price follows the date and live prices (today's price, a
  /// past day's stored price, or empty when there is none).
  void _followPrice() {
    if (!_vm.priceTouched && _price.text != _vm.priceText) _price.text = _vm.priceText;
  }

  @override
  void dispose() {
    _vm.removeListener(_followPrice);
    _quantity.dispose();
    _price.dispose();
    _fee.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dayOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _vm.date.isAfter(today) ? today : _vm.date,
      firstDate: DateTime.utc(_firstYear),
      lastDate: today,
    );
    if (picked == null) return;
    _vm.setDate(picked);
  }

  Future<void> _save() async {
    final saved = await _vm.save();
    if (!mounted) return;
    if (saved == null) {
      _showField(_vm.errorField);
      return;
    }
    HapticFeedback.mediumImpact();
    // S3 flashes the saved row (handoff "Motion": save transaction).
    _done(
      _vm.savedMessage,
      HoldingDetailArgs(saved.holdingId, flashTransactionId: saved.transactionId),
    );
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmSheet(
      context,
      title: 'İşlem silinsin mi?',
      body: 'Bu işlem kalıcı olarak silinir; miktar ve getiri yeniden hesaplanır.',
      confirmLabel: 'Sil',
    );
    if (!confirmed || !mounted) return;
    final id = await _vm.delete();
    if (id == null || !mounted) return;
    _done('İşlem silindi.', HoldingDetailArgs(id));
  }

  /// Scrolls the field an error is about into view once it is drawn with
  /// its `negative` border. The error box scrolls itself too; when both
  /// cannot be on screen, the box wins.
  void _showField(TxField? field) {
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _fieldKeys[field]!.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: BirikimMotion.shake,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  /// Shows the toast and lands on S3 of the holding, over the dashboard,
  /// whether S5 was opened from S3 or from S4.
  void _done(String message, HoldingDetailArgs s3) {
    showBirikimToast(context, message);
    Navigator.pushNamedAndRemoveUntil(context, Routes.holding, (r) => r.isFirst, arguments: s3);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TransactionFormViewModel>();
    final c = context.colors;

    return Scaffold(
      appBar: BirikimTopBar.cancel(title: vm.title, onCancel: () => Navigator.maybePop(context)),
      body: Column(
        children: [
          Expanded(
            // Not a lazy list: the error box must be built to scroll itself
            // into view when it appears below the fold.
            child: SingleChildScrollView(
              padding: _contentPad,
              // "İşlemi sil" ends the column; its 48 dp hit area reaches 2 dp
              // into the bottom padding.
              child: HitSlop(
                margin: const EdgeInsets.only(bottom: _deleteSlop),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: _fields(vm, c),
                ),
              ),
            ),
          ),
          _SaveBar(onSave: vm.saving ? null : _save),
        ],
      ),
    );
  }

  List<Widget> _fields(TransactionFormViewModel vm, BirikimColors c) {
    final quantity = BirikimNumberField(
      key: _fieldKeys[TxField.quantity],
      label: vm.quantityLabel,
      hint: '0',
      controller: _quantity,
      onChanged: (_) => vm.setQuantity(_quantity.text),
      errorText: vm.quantityInvalid ? '' : null,
      large: true,
      // The keyboard's key moves through the fields in order.
      textInputAction: vm.isCash ? TextInputAction.done : TextInputAction.next,
    );
    final marketHint = vm.marketHint;
    return [
      if (vm.isCash)
        Text('TL nakit', style: display(28, c.ink, height: 1.15))
      else ...[
        BirikimSegmented<TxSide>(
          segments: const [
            BirikimSegment(TxSide.buy, 'Alış'),
            BirikimSegment(TxSide.sell, 'Satış'),
          ],
          selected: vm.side,
          onChanged: vm.setSide,
          activeColor: vm.side == TxSide.sell ? c.negative : c.ink,
          height: _sideHeight,
          fontSize: 15,
        ),
        _InstrumentRow(name: vm.instrument.name),
      ],
      _DateField(
        key: _fieldKeys[TxField.date],
        date: vm.date,
        invalid: vm.errorField == TxField.date,
        onTap: _pickDate,
      ),
      if (vm.dateIsVeryOld)
        Text(
          'Bu tarih 10 yıldan eski. Doğru olduğundan emin misiniz?',
          style: ui(13, FontWeight.w500, c.link),
        ),
      if (vm.isCash)
        quantity
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: _gap + _hintPull,
          children: [
            BirikimFieldPair(
              flex: (100, 125),
              stackGap: _gap,
              first: quantity,
              second: BirikimNumberField(
                key: _fieldKeys[TxField.price],
                label: 'Birim fiyat (₺)',
                controller: _price,
                onChanged: (_) => vm.setPrice(_price.text),
                errorText: vm.priceInvalid ? '' : null,
                large: true,
                textInputAction: TextInputAction.next,
              ),
            ),
            if (marketHint != null)
              Text(marketHint, style: ui(12, FontWeight.w400, c.inkFaint, height: 1.4)),
          ],
        ),
      if (!vm.isCash)
        BirikimFieldPair(
          flex: (100, 160),
          stackGap: _gap,
          first: BirikimNumberField(
            key: _fieldKeys[TxField.fee],
            label: 'Komisyon (₺)',
            hint: '0',
            controller: _fee,
            onChanged: (_) => vm.setFee(_fee.text),
            errorText: vm.errorField == TxField.fee ? '' : null,
            textInputAction: TextInputAction.next,
          ),
          second: BirikimTextField(
            label: 'Not',
            hint: vm.noteHint,
            controller: _note,
            onChanged: vm.setNote,
            maxLength: _noteMax,
            textInputAction: TextInputAction.done,
          ),
        ),
      _Summary(vm: vm),
      if (vm.error != null) _ErrorBox(message: vm.error!, shakes: vm.errorCount),
      if (vm.offlineNote case final note?)
        // Read out when it appears, like the dashboard's offline chip.
        Semantics(
          liveRegion: true,
          child: Text(note, style: ui(13, FontWeight.w500, c.inkMuted, height: 1.4)),
        ),
      if (vm.isEditing) BirikimButton.textDanger(label: 'İşlemi sil', onPressed: _delete),
    ];
  }
}

/// "Enstrüman" and the instrument name on a `track` fill; not editable.
class _InstrumentRow extends StatelessWidget {
  const _InstrumentRow({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: Container(
        padding: _instrumentPad,
        decoration: BoxDecoration(
          color: c.track,
          borderRadius: BorderRadius.circular(BirikimRadius.input),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Enstrüman', style: ui(14, FontWeight.w500, c.inkMuted)),
            // Wraps instead of overflowing with large text.
            Flexible(
              child: Text(
                name,
                style: ui(14, FontWeight.w600, c.ink),
                textAlign: isLargeText(context) ? TextAlign.end : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tarih": a field-styled box that opens the date picker (max today).
class _DateField extends StatelessWidget {
  const _DateField({super.key, required this.date, required this.invalid, required this.onTap});

  final DateTime date;

  /// `negative` border, like a text field in its error state.
  final bool invalid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BirikimSpace.labelGap,
      children: [
        // The field below says it with the date.
        ExcludeSemantics(child: Text('Tarih', style: ui(13, FontWeight.w500, c.inkMuted))),
        Semantics(
          button: true,
          label: 'Tarih ${f.date(date)}',
          onTap: onTap,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              height: BirikimSize.input,
              padding: const EdgeInsets.symmetric(horizontal: BirikimSpace.inputPadX),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(BirikimRadius.input),
                border: Border.all(color: invalid ? c.negative : c.borderInput),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(f.date(date), style: ui(16, FontWeight.w500, c.ink))),
                  Icon(Icons.calendar_today_outlined, size: _iconSize, color: c.ink),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Live summary card: Tutar, Komisyon and Toplam (cash: Toplam only); a
/// sell adds what is held on the date and the gain it will realise.
class _Summary extends StatelessWidget {
  const _Summary({required this.vm});

  final TransactionFormViewModel vm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final amount = vm.amount, total = vm.total, realised = vm.realisedPreview;
    final unit = vm.instrument.unit;
    final held = f.quantity(vm.heldOnDate, maxDecimals: vm.instrument.maxDecimals);
    final rows = <(String, String, Color)>[
      if (!vm.isCash) ...[
        ('Tutar', amount == null ? '—' : f.tl(amount), c.ink),
        (vm.side == TxSide.buy ? 'Komisyon (eklenir)' : 'Komisyon (düşülür)', f.tl(vm.fee), c.ink),
        if (vm.side == TxSide.sell) ...[
          ('O tarihte elde', '$held $unit', c.ink),
          (
            'Gerçekleşecek kâr/zarar',
            f.signedMoney(realised, DisplayUnit.tryLira),
            c.gain(realised),
          ),
        ],
      ],
    ];
    return BirikimCard(
      padding: _summaryPad,
      radius: BirikimRadius.row,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _summaryGap,
        children: [
          for (final (k, v, color) in rows)
            MergeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: BirikimSpace.fieldGap,
                children: [
                  Flexible(child: Text(k, style: ui(14, FontWeight.w500, c.inkMuted))),
                  Text(
                    v,
                    style: ui(14, FontWeight.w600, color),
                    semanticsLabel: unknownSemantics(v),
                  ),
                ],
              ),
            ),
          MergeSemantics(
            child: Container(
              padding: EdgeInsets.only(top: rows.isEmpty ? 0 : _summaryGap),
              decoration: rows.isEmpty
                  ? null
                  : BoxDecoration(
                      border: Border(top: BorderSide(color: c.divider)),
                    ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text('Toplam', style: ui(14, FontWeight.w600, c.ink)),
                  Flexible(
                    // Shrinks rather than breaking the figure with large text.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        total == null ? '—' : f.tl(total),
                        style: display(26, c.ink),
                        textAlign: TextAlign.end,
                        semanticsLabel: total == null ? unknownSemantics('—') : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The first validation error on a `negativeBg` fill. Each failed save
/// (a new [shakes] count) shakes it ±4 dp with a heavy haptic and scrolls
/// it into view (handoff "Motion & haptics"). No shake when animations are
/// turned off.
class _ErrorBox extends StatefulWidget {
  const _ErrorBox({required this.message, required this.shakes});

  final String message;
  final int shakes;

  @override
  State<_ErrorBox> createState() => _ErrorBoxState();
}

class _ErrorBoxState extends State<_ErrorBox> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: BirikimMotion.shake);

  /// The prototype's `bkshake` keyframes: 0, −4, +4, −2, 0 dp.
  static final _offset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0, end: -4), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -4, end: 4), weight: 25),
    TweenSequenceItem(tween: Tween(begin: 4, end: -2), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -2, end: 0), weight: 25),
  ]).chain(CurveTween(curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _signal());
  }

  @override
  void didUpdateWidget(_ErrorBox old) {
    super.didUpdateWidget(old);
    if (old.shakes != widget.shakes || old.message != widget.message) _signal();
  }

  void _signal() {
    if (!mounted) return;
    HapticFeedback.heavyImpact();
    // Said on every failed save, also when the message is the same as last
    // time (a live region only speaks when its text changes).
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.message,
      Directionality.of(context),
      assertiveness: Assertiveness.assertive,
    );
    Scrollable.ensureVisible(context, duration: BirikimMotion.shake, alignmentPolicy: _keepVisible);
    if (!MediaQuery.of(context).disableAnimations) _shake.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(
        offset: Offset(_shake.isAnimating ? _offset.evaluate(_shake) : 0, 0),
        child: child,
      ),
      // Announced by _signal; not a live region too, or the first error
      // would be read twice.
      child: Semantics(
        container: true,
        child: Container(
          padding: _errorPad,
          decoration: BoxDecoration(
            color: c.negativeBg,
            borderRadius: BorderRadius.circular(BirikimRadius.input),
          ),
          child: Text(widget.message, style: ui(14, FontWeight.w500, c.negativeInk, height: 1.4)),
        ),
      ),
    );
  }
}

/// Scroll only as far as needed to bring the error box on screen.
const _keepVisible = ScrollPositionAlignmentPolicy.keepVisibleAtEnd;

/// The pinned "Kaydet" bar: paper with a top border.
class _SaveBar extends StatelessWidget {
  const _SaveBar({required this.onSave});

  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: _barPad,
          child: BirikimButton(label: 'Kaydet', onPressed: onSave),
        ),
      ),
    );
  }
}

// Layout values from the prototype that have no token of their own.
const _contentPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 4, BirikimSpace.screenX, 40);
const _gap = 14.0;
const _sideHeight = 42.0;
const _instrumentPad = EdgeInsets.symmetric(horizontal: 14, vertical: 12);

/// The price hint sits 6 dp closer to the fields than the usual gap.
const _hintPull = -6.0;
const _noteMax = 60;
const _iconSize = 18.0;
const _summaryPad = EdgeInsets.symmetric(horizontal: 16, vertical: 14);
const _summaryGap = 10.0;
const _barPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 12, BirikimSpace.screenX, 20);
const _firstYear = 1950;
const _deleteSlop = (kMinInteractiveDimension - BirikimSize.minTouch) / 2;
const _errorPad = EdgeInsets.symmetric(horizontal: 14, vertical: 12);
