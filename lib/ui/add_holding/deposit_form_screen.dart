import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../shared/birikim_button.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_input.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_toast.dart';
import '../shared/birikim_top_bar.dart';
import '../shared/hit_slop.dart';
import '../shared/shake.dart';
import '../shared/text_scale.dart';
import 'deposit_form_view_model.dart';

/// S4 deposit form (design handoff "Deposit form"): bank, principal and rate,
/// start date, term presets with "Özel", note, a live summary and a sticky
/// "Mevduatı kaydet". Also edits a deposit's terms from S3.
class DepositFormScreen extends StatefulWidget {
  const DepositFormScreen({super.key});

  @override
  State<DepositFormScreen> createState() => _DepositFormScreenState();
}

class _DepositFormScreenState extends State<DepositFormScreen> {
  // Seeded from the ViewModel (edit mode); every edit is reported back to it.
  late final _bank = _field((vm) => vm.bank, (vm, v) => vm.setBank(v));
  late final _principal = _field((vm) => vm.principalText, (vm, v) => vm.setPrincipal(v));
  late final _rate = _field((vm) => vm.rateText, (vm, v) => vm.setRate(v));
  late final _note = _field((vm) => vm.note, (vm, v) => vm.setNote(v));
  late final _custom = _field((vm) => vm.customText, (vm, v) => vm.setCustom(v));

  /// Each markable field, to scroll the one an error is about into view.
  final _fieldKeys = {for (final f in DepositField.values) f: GlobalKey()};

  TextEditingController _field(
    String Function(DepositFormViewModel) read,
    void Function(DepositFormViewModel, String) write,
  ) {
    final vm = context.read<DepositFormViewModel>();
    final c = TextEditingController(text: read(vm));
    c.addListener(() {
      if (c.text != read(vm)) write(vm, c.text);
    });
    return c;
  }

  @override
  void dispose() {
    for (final c in [_bank, _principal, _rate, _note, _custom]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DepositFormViewModel>();
    final c = context.colors;
    final error = vm.error;

    return Scaffold(
      appBar: BirikimTopBar(title: vm.title),
      body: Column(
        children: [
          Expanded(
            // Not a lazy list: a field scrolled out of sight must stay built,
            // so an error about it can scroll it back into view.
            child: SingleChildScrollView(
              padding: _contentPad,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BirikimTextField(
                    key: _fieldKeys[DepositField.bank],
                    label: 'Banka',
                    hint: 'ör. Akbank',
                    controller: _bank,
                    errorText: vm.errorField == DepositField.bank ? '' : null,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: _gap),
                  BirikimFieldPair(
                    flex: (14, 10),
                    stackGap: _gap,
                    first: BirikimNumberField(
                      key: _fieldKeys[DepositField.principal],
                      label: 'Anapara (₺)',
                      hint: '150.000',
                      controller: _principal,
                      errorText: vm.errorField == DepositField.principal ? '' : null,
                      textInputAction: TextInputAction.next,
                    ),
                    second: BirikimNumberField(
                      key: _fieldKeys[DepositField.rate],
                      label: 'Yıllık brüt faiz (%)',
                      hint: '42',
                      controller: _rate,
                      errorText: vm.errorField == DepositField.rate ? '' : null,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                  const SizedBox(height: _gap),
                  _DateField(
                    key: _fieldKeys[DepositField.startDate],
                    label: 'Başlangıç tarihi',
                    value: vm.startDate,
                    last: vm.today,
                    invalid: vm.errorField == DepositField.startDate,
                    onChanged: vm.setStartDate,
                  ),
                  const SizedBox(height: _gap),
                  // The gap is part of the picker's list item so the chips'
                  // hit area can reach into it (a list item only takes taps
                  // inside its own bounds).
                  Padding(
                    padding: const EdgeInsets.only(bottom: _gap),
                    child: _TermPicker(custom: _custom, customKey: _fieldKeys[DepositField.term]!),
                  ),
                  BirikimTextField(
                    label: 'Not (isteğe bağlı)',
                    controller: _note,
                    textInputAction: TextInputAction.done,
                  ),
                  const SizedBox(height: _gap),
                  const _Summary(),
                  if (error != null) ...[
                    const SizedBox(height: _gap),
                    _ErrorBox(message: error, count: vm.errorCount),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: _barPad,
            decoration: BoxDecoration(
              color: c.bg,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: SafeArea(
              top: false,
              child: BirikimButton(
                label: 'Mevduatı kaydet',
                onPressed: vm.saving ? null : () => _save(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Scrolls the field an error is about into view once it is drawn with
  /// its `negative` border.
  void _showField(DepositField? field) {
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _fieldKeys[field]!.currentContext;
      if (target == null || !target.mounted) return;
      Scrollable.ensureVisible(
        target,
        duration: BirikimMotion.of(target, BirikimMotion.shake),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  /// New deposit: S4 is replaced by S3 of the new holding. Edit: back to S3.
  Future<void> _save(BuildContext context) async {
    final vm = context.read<DepositFormViewModel>();
    final nav = Navigator.of(context);
    final editing = vm.isEditing;
    FocusScope.of(context).unfocus(); // close the keyboard so the error box shows
    final id = await vm.save();
    if (id == null) {
      HapticFeedback.heavyImpact();
      _showField(vm.errorField);
      return;
    }
    HapticFeedback.mediumImpact();
    // The toast sits in the root overlay, so it outlives this route.
    if (context.mounted) {
      showBirikimToast(context, editing ? 'Mevduat güncellendi.' : 'Mevduat eklendi.');
    }
    if (editing) {
      nav.pop();
    } else {
      nav.pushReplacementNamed(Routes.holding, arguments: id);
    }
  }
}

/// Read-only field that opens the date picker, limited to [last]; shows the
/// date as `21.10.2026`.
class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.last,
    required this.invalid,
    required this.onChanged,
  });

  final String label;
  final DateTime value;
  final DateTime last;

  /// `negative` border, like a text field in its error state.
  final bool invalid;
  final ValueChanged<DateTime> onChanged;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: value.isAfter(last) ? last : value,
      firstDate: DateTime.utc(2000),
      lastDate: last,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BirikimSpace.labelGap,
      children: [
        // The field below says it with the date.
        ExcludeSemantics(child: Text(label, style: ui(13, FontWeight.w500, c.inkMuted))),
        Semantics(
          button: true,
          label: '$label ${f.date(value)}',
          onTap: () => _pick(context),
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _pick(context),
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
                  Expanded(child: Text(f.date(value), style: ui(16, FontWeight.w500, c.ink))),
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

/// "Vade (gün)": preset chips 32 / 92 / 181 / 365 / Özel; "Özel" reveals a
/// field for the number of days.
class _TermPicker extends StatelessWidget {
  const _TermPicker({required this.custom, required this.customKey});

  final TextEditingController custom;

  /// Key of the "Özel" days field, the one a term error is about (the
  /// presets are always valid).
  final GlobalKey customKey;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DepositFormViewModel>();
    final c = context.colors;
    Widget chip(int? days) => _TermChip(
      label: days == null ? 'Özel' : f.n0(days),
      semanticLabel: days == null ? 'Özel vade' : '${f.n0(days)} gün',
      selected: vm.preset == days,
      onTap: () => vm.choosePreset(days),
    );
    // The 44 dp chips take taps 2 dp above and below (48 dp), in the gaps
    // around the row; the outer slop reaches into the gap under the picker.
    return HitSlop(
      margin: const EdgeInsets.only(bottom: _chipSlop),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: BirikimSpace.labelGap,
        children: [
          Text('Vade (gün)', style: ui(13, FontWeight.w500, c.inkMuted)),
          HitSlop(
            margin: const EdgeInsets.symmetric(vertical: _chipSlop),
            child: isLargeText(context)
                // Large text: "Özel" gets a line of its own, so no chip is
                // too narrow for its label.
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: _chipGap,
                    children: [
                      Row(
                        spacing: _chipGap,
                        children: [
                          for (final days in DepositFormViewModel.presets)
                            Expanded(child: chip(days)),
                        ],
                      ),
                      chip(null),
                    ],
                  )
                : Row(
                    spacing: _chipGap,
                    children: [
                      for (final days in [...DepositFormViewModel.presets, null])
                        Expanded(child: chip(days)),
                    ],
                  ),
          ),
          if (vm.isCustom)
            BirikimTextField(
              key: customKey,
              errorText: vm.errorField == DepositField.term ? '' : null,
              semanticLabel: 'Vade, gün sayısı',
              hint: 'Gün sayısı',
              controller: custom,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
            ),
        ],
      ),
    );
  }
}

/// One 44 dp term chip; the selected one has an `ink` fill.
class _TermChip extends StatelessWidget {
  const _TermChip({
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });

  final String label, semanticLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: BirikimMotion.of(context, BirikimMotion.toastIn),
          // At least 44 dp; grows with large text.
          constraints: const BoxConstraints(minHeight: BirikimSize.minTouch),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.ink : c.surface,
            borderRadius: BorderRadius.circular(_chipRadius),
            border: Border.all(color: selected ? c.ink : c.borderInput),
          ),
          child: Text(
            label,
            style: ui(14, FontWeight.w600, selected ? c.onInk : c.ink),
            textAlign: isLargeText(context) ? TextAlign.center : null,
          ),
        ),
      ),
    );
  }
}

/// Live summary on a `surfaceHighlight` card: Vade sonu, Vade sonu değeri and
/// Brüt faiz getirisi; "—" until the terms are valid (Vade sonu needs only
/// the start date and term).
class _Summary extends StatelessWidget {
  const _Summary();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DepositFormViewModel>();
    final q = vm.quote, maturity = vm.maturityDate;
    final c = context.colors;
    return BirikimCard(
      padding: _summaryPad,
      radius: BirikimRadius.row,
      color: c.surfaceHighlight,
      borderColor: c.goldBorder,
      child: Column(
        spacing: _summaryGap,
        children: [
          _SummaryRow('Vade sonu', maturity == null ? '—' : f.date(maturity)),
          _SummaryRow('Vade sonu değeri', q == null ? '—' : f.tl(q.valueAtMaturity)),
          _SummaryRow(
            'Brüt faiz getirisi',
            q == null ? '—' : '+${f.tl(q.interest)}',
            color: q == null ? null : c.positive,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.color});

  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MergeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: BirikimSpace.fieldGap,
        children: [
          Flexible(child: Text(label, style: ui(14, FontWeight.w500, c.inkMuted))),
          Text(
            value,
            style: ui(14, FontWeight.w600, color ?? c.ink),
            semanticsLabel: unknownSemantics(value),
          ),
        ],
      ),
    );
  }
}

// Layout values from the prototype that have no token of their own.
const _contentPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 4, BirikimSpace.screenX, 24);
const _gap = 14.0;
const _chipGap = 6.0, _chipRadius = 10.0;
const _chipSlop = (kMinInteractiveDimension - BirikimSize.minTouch) / 2;
const _iconSize = 18.0;
const _summaryPad = EdgeInsets.symmetric(horizontal: 16, vertical: 14);
const _summaryGap = 8.0;
const _errorPad = EdgeInsets.symmetric(horizontal: 14, vertical: 12);
const _barPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 12, BirikimSpace.screenX, 20);

/// The validation error on a `negativeBg` fill. The save button is out of
/// sight of it, so every failed save (a new [count]) announces the message,
/// also when it is the same as last time, which a live region would not,
/// and shakes it ±4 dp (handoff "Motion & haptics"; the heavy haptic comes
/// with the failed save).
class _ErrorBox extends StatefulWidget {
  const _ErrorBox({required this.message, required this.count});

  final String message;
  final int count;

  @override
  State<_ErrorBox> createState() => _ErrorBoxState();
}

class _ErrorBoxState extends State<_ErrorBox> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _announce());
  }

  @override
  void didUpdateWidget(_ErrorBox old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count || old.message != widget.message) _announce();
  }

  void _announce() {
    if (!mounted) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      widget.message,
      Directionality.of(context),
      assertiveness: Assertiveness.assertive,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Shake(
      signal: (widget.count, widget.message),
      child: Semantics(
        container: true,
        child: Container(
          padding: _errorPad,
          decoration: BoxDecoration(
            color: c.negativeBg,
            borderRadius: BorderRadius.circular(BirikimRadius.input),
          ),
          child: Text(widget.message, style: ui(14, FontWeight.w500, c.negativeInk)),
        ),
      ),
    );
  }
}
