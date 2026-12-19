import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// Shakes [child] ±4 dp over [BirikimMotion.shake] when it first appears
/// and each time [signal] changes, e.g. a validation error box on every
/// failed save (handoff "Motion & haptics": validation error). The caller
/// adds the heavy haptic. No shake when animations are turned off.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.signal, required this.child});

  /// A new value shakes again, e.g. `(errorCount, message)`.
  final Object? signal;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: BirikimMotion.shake);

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
    WidgetsBinding.instance.addPostFrameCallback((_) => _shake());
  }

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.signal != widget.signal) _shake();
  }

  void _shake() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (_, child) => Transform.translate(
      offset: Offset(_controller.isAnimating ? _offset.evaluate(_controller) : 0, 0),
      child: child,
    ),
    child: widget.child,
  );
}
