import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// A number that counts up to its new value when [value] changes (handoff
/// "Motion"). The first build shows [value] directly; each later change
/// animates from the value currently on screen to the new one over
/// [BirikimMotion.countUpValue] with an ease-out-cubic curve.
///
/// When [restartKey] changes (e.g. the display unit), the count instead starts
/// from 0.82 × the new value over [BirikimMotion.countUpUnit], as the old
/// figure is in another unit.
///
/// Every frame goes through [format], so any `tr_format` function fits:
/// `CountUpText(value: total, format: (v) => money(v, unit))`. Use
/// [CountUpText.builder] when the number needs more than one style (S2 hero).
class CountUpText extends StatefulWidget {
  const CountUpText({
    super.key,
    required this.value,
    required String Function(double value) this.format,
    this.style,
    this.textAlign,
    this.restartKey,
  }) : builder = null;

  const CountUpText.builder({
    super.key,
    required this.value,
    required Widget Function(BuildContext context, double value) this.builder,
    this.restartKey,
  }) : format = null,
       style = null,
       textAlign = null;

  final double value;
  final String Function(double value)? format;
  final TextStyle? style;
  final TextAlign? textAlign;

  /// Builds the widget for the in-between value, instead of [format].
  final Widget Function(BuildContext context, double value)? builder;

  /// A change restarts the count from 0.82 × [value] (unit switch).
  final Object? restartKey;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

/// Unit switch: the total counts from this fraction of the target (tokens.json).
const _restartFrom = 0.82;

class _CountUpTextState extends State<CountUpText> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BirikimMotion.countUpValue,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: BirikimMotion.countCurve,
  );
  late double _from = widget.value;

  double get _current => _from + (widget.value - _from) * _curve.value;

  @override
  void didUpdateWidget(CountUpText old) {
    super.didUpdateWidget(old);
    final restart = old.restartKey != widget.restartKey;
    if (!restart && old.value == widget.value) return;
    // Where the number is on screen right now, computed against the old target.
    final shown = _from + (old.value - _from) * _curve.value;
    _from = restart ? widget.value * _restartFrom : shown;
    _controller.duration = restart ? BirikimMotion.countUpUnit : BirikimMotion.countUpValue;
    // Reduced motion: show the new value at once.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final v = _current;
      return widget.builder?.call(context, v) ??
          Text(widget.format!(v), style: widget.style, textAlign: widget.textAlign);
    },
  );
}
