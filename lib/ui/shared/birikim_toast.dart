import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// Layout values of the prototype's toast that have no shared token.
const _bottomOffset = 96.0;
const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 13);
const _checkSize = 24.0;
const _slide = 16.0;

/// tokens.json `shadow.toast`: 0 10px 24px rgba(0,0,0,0.20).
final _shadow = BoxShadow(
  color: Colors.black.withValues(alpha: 0.2),
  offset: const Offset(0, 10),
  blurRadius: 24,
);

/// The ✓ starts popping 80 ms after the toast appears (tokens.json `checkPop`).
const _checkDelay = Duration(milliseconds: 80);

/// How long the toast stays while a screen reader is on.
const _accessibleDwell = Duration(seconds: 6);

OverlayEntry? _current;

/// Whether the toast on screen belongs to the screen now shown. A toast is
/// shown just before its caller navigates to where it lands (S5 → S3), so
/// it is armed after that frame; the next screen change takes it away.
bool _armed = false;

/// Ends the toast on screen when the user moves to another screen, so a
/// message from S3 never covers Settings. Dialogs and sheets keep it.
/// Registered once in `MaterialApp.navigatorObservers`.
class ToastRouteObserver extends NavigatorObserver {
  void _changed(Route<dynamic>? route) {
    if (route is! PageRoute || !_armed) return;
    final entry = _current;
    _current = null;
    _armed = false;
    if (entry?.mounted ?? false) entry!.remove();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _changed(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _changed(newRoute);
}

/// Shows a short message near the bottom of the screen for 2.6 s
/// (design handoff "Toast"), e.g. `showBirikimToast(context, 'İşlem kaydedildi.')`.
///
/// [success] leads the message with a gold ✓ that pops in. A new toast
/// replaces the one on screen, and leaving the screen ends it
/// ([ToastRouteObserver]). The toast never takes taps.
void showBirikimToast(BuildContext context, String message, {bool success = true}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  if (_current?.mounted ?? false) _current!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      key: UniqueKey(),
      message: message,
      success: success,
      onDone: () {
        if (_current == entry) _current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  _armed = false;
  overlay.insert(entry);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_current == entry) _armed = true;
  });
}

class _Toast extends StatefulWidget {
  const _Toast({super.key, required this.message, required this.success, required this.onDone});

  final String message;
  final bool success;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with TickerProviderStateMixin {
  late final _show = AnimationController(vsync: this, duration: BirikimMotion.toastIn);
  late final _pop = AnimationController(
    vsync: this,
    duration: _checkDelay + BirikimMotion.checkPop,
  );
  late final _shown = CurvedAnimation(parent: _show, curve: Curves.easeOut);
  late final _popScale = CurvedAnimation(
    parent: _pop,
    curve: Interval(_popStart, 1, curve: BirikimMotion.popCurve),
  );
  late final _popOpacity = CurvedAnimation(parent: _pop, curve: Interval(_popStart, 0.75));
  Timer? _dwell;

  double get _popStart => _checkDelay.inMilliseconds / _pop.duration!.inMilliseconds;

  @override
  void initState() {
    super.initState();
    _show.forward();
    _pop.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A screen reader needs longer to reach and read the message.
    _dwell ??= Timer(
      MediaQuery.accessibleNavigationOf(context) ? _accessibleDwell : BirikimMotion.toastDwell,
      () async {
        await _show.reverse();
        widget.onDone();
      },
    );
  }

  @override
  void dispose() {
    _dwell?.cancel();
    _shown.dispose();
    _popScale.dispose();
    _popOpacity.dispose();
    _show.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final media = MediaQuery.of(context);
    final still = media.disableAnimations;

    final check = AnimatedBuilder(
      animation: _pop,
      builder: (_, child) => Opacity(
        opacity: still ? 1 : _popOpacity.value,
        child: Transform.scale(scale: still ? 1 : 0.3 + 0.7 * _popScale.value, child: child),
      ),
      child: Container(
        width: _checkSize,
        height: _checkSize,
        decoration: BoxDecoration(color: c.gold, shape: BoxShape.circle),
        alignment: Alignment.center,
        // The prototype keeps the tick light in both themes.
        // Decoration: the message says it.
        child: ExcludeSemantics(
          child: Text('✓', style: ui(13, FontWeight.w700, BirikimColors.light.surface)),
        ),
      ),
    );

    final toast = Container(
      padding: _padding,
      decoration: BoxDecoration(
        color: c.ink,
        borderRadius: BorderRadius.circular(BirikimRadius.button),
        boxShadow: [_shadow],
      ),
      child: Row(
        spacing: BirikimSpace.fieldGap,
        children: [
          if (widget.success) check,
          Expanded(
            child: Text(widget.message, style: ui(14, FontWeight.w500, c.onInk, height: 1.4)),
          ),
        ],
      ),
    );

    return Positioned(
      left: BirikimSpace.screenX,
      right: BirikimSpace.screenX,
      // Above the system navigation bar too, so it clears bottom bars that
      // sit on that inset (S3 "Alış ekle / Satış ekle", the S2 FAB), or
      // above the keyboard when it is open.
      bottom: _bottomOffset + math.max(media.viewInsets.bottom, media.viewPadding.bottom),
      child: IgnorePointer(
        child: Semantics(
          liveRegion: true,
          container: true,
          child: AnimatedBuilder(
            animation: _shown,
            builder: (_, child) => Opacity(
              opacity: _shown.value,
              child: Transform.translate(
                offset: Offset(0, still ? 0 : _slide * (1 - _shown.value)),
                child: child,
              ),
            ),
            child: Material(type: MaterialType.transparency, child: toast),
          ),
        ),
      ),
    );
  }
}
