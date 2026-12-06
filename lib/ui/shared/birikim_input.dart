import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format/tr_format.dart';
import '../../core/theme/birikim_theme.dart';
import 'text_scale.dart';

/// Labelled text input (design handoff "Fields", S1/S4/S5). The label (13/500,
/// `inkMuted`) sits above a 52 dp box with 12 dp corners, a 1 dp `borderInput`
/// border and `surface` fill. The border turns `gold` on focus and `negative`
/// when [errorText] is set; the message is shown under the box.
class BirikimTextField extends StatefulWidget {
  const BirikimTextField({
    super.key,
    this.label,
    this.semanticLabel,
    this.hint,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.suffix,
    this.helper,
    this.errorText,
    this.obscureText = false,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.maxLength,
    this.autofillHints,
    this.enabled = true,
    this.large = false,
  });

  /// Text above the box; null for a bare box such as the S4 search field.
  final String? label;

  /// The field's name for screen readers when it has no [label], e.g.
  /// "Kripto ara"; defaults to [label].
  final String? semanticLabel;

  /// Placeholder shown while the field is empty, e.g. "ornek@eposta.com".
  final String? hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Unit or symbol inside the box on the right, e.g. "%" or "gr".
  final String? suffix;

  /// Small note under the box, e.g. the market price hint on S5. Hidden while
  /// [errorText] is shown.
  final String? helper;

  /// Non-null puts the field in its error state: `negative` border and this
  /// message under the box. An empty string only colours the border, for
  /// forms that show the message in a separate error box.
  final String? errorText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;

  /// Hard limit on the length; no counter is shown (S5 note: 60).
  final int? maxLength;
  final Iterable<String>? autofillHints;
  final bool enabled;

  /// 18/600 input text for the amounts that matter (S5 quantity and price)
  /// instead of the default 16/500.
  final bool large;

  @override
  State<BirikimTextField> createState() => _BirikimTextFieldState();
}

class _BirikimTextFieldState extends State<BirikimTextField> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());
  TextEditingController? _ownController;
  TextEditingController get _controller =>
      widget.controller ?? (_ownController ??= TextEditingController());

  /// Whether the field is empty, so the hint shows.
  late bool _empty = _controller.text.isEmpty;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
    _controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(BirikimTextField old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      (old.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
    if (old.controller != widget.controller) {
      (old.controller ?? _ownController)?.removeListener(_onText);
      _controller.addListener(_onText);
      _onText();
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _controller.removeListener(_onText);
    _ownFocus?.dispose();
    _ownController?.dispose();
    super.dispose();
  }

  void _onFocus() => setState(() {});

  void _onText() {
    if (_controller.text.isEmpty != _empty) setState(() => _empty = _controller.text.isEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hasError = widget.errorText != null;
    final message = hasError ? widget.errorText! : widget.helper;
    final border = hasError ? c.negative : (_focus.hasFocus ? c.gold : c.borderInput);
    final size = widget.large ? 18.0 : 16.0;
    final weight = widget.large ? FontWeight.w600 : FontWeight.w500;

    final box = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? _focus.requestFocus : null,
      // Only widens the tap area; the TextField is the screen-reader stop.
      excludeFromSemantics: true,
      child: Container(
        // 52 dp, taller only when large text wraps the hint.
        constraints: const BoxConstraints(minHeight: BirikimSize.input),
        padding: const EdgeInsets.symmetric(
          horizontal: BirikimSpace.inputPadX,
          vertical: BirikimSpace.labelGap,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(BirikimRadius.input),
          border: Border.all(color: border),
        ),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              // The visible label is a sibling, so name the field here
              // (InputDecoration.labelText would change the look). Its own
              // node: next to rows that are nodes of their own, a lone field
              // would otherwise be merged into the enclosing node.
              child: Semantics(
                container: true,
                label: widget.semanticLabel ?? widget.label,
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  onChanged: widget.onChanged,
                  onSubmitted: widget.onSubmitted,
                  obscureText: widget.obscureText,
                  keyboardType: widget.keyboardType,
                  textInputAction: widget.textInputAction,
                  inputFormatters: widget.inputFormatters,
                  maxLength: widget.maxLength,
                  autofillHints: widget.autofillHints,
                  enabled: widget.enabled,
                  style: ui(size, weight, c.ink),
                  cursorColor: c.ink,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    counterText: '',
                    // Large text wraps a long hint ("Ara: fon kodu veya adı")
                    // instead of cutting it off. Dropped once there is text,
                    // so the field doesn't keep the wrapped hint's height.
                    hintText: _empty ? widget.hint : null,
                    hintMaxLines: _hintMaxLines,
                    hintStyle: ui(size, weight, c.placeholder),
                  ),
                ),
              ),
            ),
            if (widget.suffix != null)
              Text(widget.suffix!, style: ui(size, FontWeight.w500, c.inkFaint)),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: BirikimSpace.labelGap,
      children: [
        if (widget.label != null)
          ExcludeSemantics(child: Text(widget.label!, style: ui(13, FontWeight.w500, c.inkMuted))),
        box,
        if (message != null && message.isNotEmpty)
          Text(
            message,
            style: hasError
                ? ui(12, FontWeight.w500, c.negative, height: 1.4)
                : ui(12, FontWeight.w400, c.inkFaint, height: 1.4),
          ),
      ],
    );
  }
}

/// [BirikimTextField] for amounts: decimal keyboard, accepts only digits, `.`
/// and `,`, and reports the value parsed with [parseNumber] (Turkish format,
/// `5.650,00` → 5650.0). [onChanged] gets null for empty or unparsable text.
class BirikimNumberField extends StatelessWidget {
  const BirikimNumberField({
    super.key,
    required this.label,
    this.hint,
    this.controller,
    this.focusNode,
    this.onChanged,
    this.suffix,
    this.helper,
    this.errorText,
    this.textInputAction,
    this.enabled = true,
    this.large = false,
  });

  final String label;
  final String? hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;

  /// The parsed value after every edit; null when empty or not a number.
  final ValueChanged<double?>? onChanged;
  final String? suffix;
  final String? helper;
  final String? errorText;
  final TextInputAction? textInputAction;
  final bool enabled;
  final bool large;

  static final _allowed = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

  @override
  Widget build(BuildContext context) => BirikimTextField(
    label: label,
    hint: hint,
    controller: controller,
    focusNode: focusNode,
    onChanged: onChanged == null ? null : (s) => onChanged!(parseNumber(s)),
    suffix: suffix,
    helper: helper,
    errorText: errorText,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    textInputAction: textInputAction,
    inputFormatters: [_allowed],
    enabled: enabled,
    large: large,
  );
}

/// Two fields side by side, sharing the width [flex.$1] : [flex.$2] (S4
/// "Anapara | Faiz", S5 "Miktar | Birim fiyat"). With large text they stack,
/// [stackGap] apart, so labels and figures keep their width.
class BirikimFieldPair extends StatelessWidget {
  const BirikimFieldPair({
    super.key,
    required this.first,
    required this.second,
    required this.flex,
    required this.stackGap,
  });

  final Widget first, second;
  final (int, int) flex;
  final double stackGap;

  @override
  Widget build(BuildContext context) {
    if (isLargeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: stackGap,
        children: [first, second],
      );
    }
    return Row(
      spacing: BirikimSpace.gridGap,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: flex.$1, child: first),
        Expanded(flex: flex.$2, child: second),
      ],
    );
  }
}

/// Lines a hint may take before it is cut off with an ellipsis.
const _hintMaxLines = 3;
