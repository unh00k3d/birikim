import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// Lowest opacity of a pulsing figure (handoff "Refresh": values pulse to 40 %).
const _dim = 0.4;

/// While [active], pulses the figures below it between full and 40 % opacity,
/// one 1.1 s ease-in-out cycle after another (handoff "Motion", price
/// refresh). Figures pick up the shared opacity with [RefreshPulse.of], e.g.
/// `FadeTransition(opacity: RefreshPulse.of(context), child: …)`, so they
/// all pulse in step. When [active] turns off the current cycle finishes, so
/// nothing jumps back to full opacity. No pulse when animations are disabled.
class RefreshPulse extends StatefulWidget {
  const RefreshPulse({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  /// The opacity for figures under the nearest [RefreshPulse]; always 1
  /// without one.
  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PulseScope>()?.opacity ??
      kAlwaysCompleteAnimation;

  @override
  State<RefreshPulse> createState() => _RefreshPulseState();
}

class _RefreshPulseState extends State<RefreshPulse> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: BirikimMotion.refreshPulse);
  late final Animation<double> _opacity = TweenSequence([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: _dim).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
    TweenSequenceItem(
      tween: Tween(begin: _dim, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 1,
    ),
  ]).animate(_controller);
  bool _running = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(RefreshPulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (run == _running) return;
    _running = run;
    if (run) {
      _controller.repeat();
    } else {
      _controller.forward(); // finish the cycle, back at full opacity
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PulseScope(opacity: _opacity, child: widget.child);
}

class _PulseScope extends InheritedWidget {
  const _PulseScope({required this.opacity, required super.child});

  final Animation<double> opacity;

  @override
  bool updateShouldNotify(_PulseScope old) => old.opacity != opacity;
}
