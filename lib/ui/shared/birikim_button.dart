import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';
import 'hit_slop.dart';

/// Visual style of a [BirikimButton] (design handoff, S1/S3/S5 and sheets).
enum BirikimButtonVariant {
  /// Ink fill, light text: the main action ("Giriş yap", "Kaydet", "Alış ekle").
  primary,

  /// Negative fill, light text: selling and destructive confirms.
  danger,

  /// Surface fill with a light border: "Google ile devam et", "Vazgeç" in sheets.
  secondary,

  /// Paper fill with an ink border: the second action next to a primary one ("Satış ekle").
  outline,

  /// Text only, link colour: "Şifremi unuttum".
  text,

  /// Text only, negative colour: "Varlığı sil", "İşlemi sil".
  textDanger,
}

/// The app's button. Full width by default; 54 dp high with 14 dp corners for
/// the filled and outlined variants. Shrinks slightly while pressed and fades
/// when [onPressed] is null.
class BirikimButton extends StatefulWidget {
  const BirikimButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = BirikimButtonVariant.primary,
    this.leading,
    this.expand = true,
    this.fontSize,
    this.height,
  });

  const BirikimButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = true,
    this.fontSize,
    this.height,
  }) : variant = BirikimButtonVariant.danger;

  const BirikimButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = true,
    this.fontSize,
    this.height,
  }) : variant = BirikimButtonVariant.secondary;

  const BirikimButton.outline({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = true,
    this.fontSize,
    this.height,
  }) : variant = BirikimButtonVariant.outline;

  const BirikimButton.text({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = false,
    this.fontSize,
    this.height,
  }) : variant = BirikimButtonVariant.text;

  const BirikimButton.textDanger({
    super.key,
    required this.label,
    required this.onPressed,
    this.leading,
    this.expand = true,
    this.fontSize,
    this.height,
  }) : variant = BirikimButtonVariant.textDanger;

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final BirikimButtonVariant variant;

  /// Optional widget before the label, e.g. the Google mark.
  final Widget? leading;

  /// Fill the available width (filled variants) or hug the label.
  final bool expand;

  /// Overrides the label size: 16 by default, 15 in bottom bars and sheets,
  /// 14 for [BirikimButtonVariant.text].
  final double? fontSize;

  /// Minimum height, e.g. 50 in S3 and 52 in sheets; 54 by default (44 for
  /// the text variants). The button grows with large text.
  final double? height;

  @override
  State<BirikimButton> createState() => _BirikimButtonState();
}

/// Press feedback from the prototype (`transform: scale(.98)`), not a motion token.
const _pressDuration = Duration(milliseconds: 100);

class _BirikimButtonState extends State<BirikimButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  void _setPressed(bool v) {
    if (_enabled && v != _pressed) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isText =
        widget.variant == BirikimButtonVariant.text ||
        widget.variant == BirikimButtonVariant.textDanger;

    final (Color bg, Color fg, Color? border) = switch (widget.variant) {
      BirikimButtonVariant.primary => (c.ink, c.onInk, null),
      BirikimButtonVariant.danger => (c.negative, c.onInk, null),
      BirikimButtonVariant.secondary => (c.surface, c.ink, c.borderInput),
      BirikimButtonVariant.outline => (c.bg, c.ink, c.ink),
      BirikimButtonVariant.text => (Colors.transparent, c.link, null),
      BirikimButtonVariant.textDanger => (Colors.transparent, c.negative, null),
    };
    final size =
        widget.fontSize ??
        switch (widget.variant) {
          BirikimButtonVariant.text => 14.0,
          BirikimButtonVariant.textDanger => 15.0,
          _ => 16.0,
        };

    final label = Text(
      widget.label,
      style: ui(size, FontWeight.w600, fg),
      textAlign: TextAlign.center,
      // Two lines rather than an ellipsis with large text.
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
    final content = widget.leading == null
        ? label
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.leading!,
              const SizedBox(width: BirikimSpace.gridGap),
              Flexible(child: label),
            ],
          );

    final box = Container(
      constraints: BoxConstraints(
        minHeight: widget.height ?? (isText ? BirikimSize.minTouch : BirikimSize.buttonPrimary),
      ),
      width: widget.expand ? double.infinity : null,
      padding: EdgeInsets.symmetric(horizontal: isText ? 8 : BirikimSpace.cardPad),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(BirikimRadius.button),
        border: border == null ? null : Border.all(color: border),
      ),
      child: Center(widthFactor: widget.expand ? null : 1, heightFactor: 1, child: content),
    );

    // The 44 dp text variants take taps up to 48 dp, in the space around
    // them. Outside the Semantics: it may only grow past a box it wraps.
    return HitSlop(
      minSize: isText ? const Size(0, kMinInteractiveDimension) : Size.zero,
      child: Semantics(
        button: true,
        enabled: _enabled,
        label: widget.label,
        // excludeSemantics drops the GestureDetector's tap, so the node needs
        // its own action for TalkBack and Switch Access.
        onTap: _enabled ? widget.onPressed : null,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: (_) => _setPressed(true),
          onTapUp: (_) => _setPressed(false),
          onTapCancel: () => _setPressed(false),
          child: AnimatedOpacity(
            opacity: _enabled ? 1 : 0.4,
            duration: BirikimMotion.of(context, BirikimMotion.toastIn),
            child: AnimatedScale(
              scale: _pressed ? 0.98 : 1,
              duration: BirikimMotion.of(context, _pressDuration),
              child: box,
            ),
          ),
        ),
      ),
    );
  }
}
