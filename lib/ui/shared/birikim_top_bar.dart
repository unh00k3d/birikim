import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// 56 dp top bar for sub-screens (design handoff "Screens"). Two layouts:
///
/// - [BirikimTopBar.new]: a 44 dp "←" back button, the title on the left and
///   an optional caption on the right (S3 unit, S4 "1 / 2", S6).
/// - [BirikimTopBar.cancel]: "Vazgeç" on the left and a centred title (S5).
///
/// Use it as `Scaffold.appBar`; it adds the status-bar inset itself.
class BirikimTopBar extends StatelessWidget implements PreferredSizeWidget {
  const BirikimTopBar({
    super.key,
    required this.title,
    this.onBack,
    this.caption,
    this.captionSemanticsLabel,
  }) : onCancel = null,
       cancelLabel = 'Vazgeç';

  const BirikimTopBar.cancel({
    super.key,
    required this.title,
    required this.onCancel,
    this.cancelLabel = 'Vazgeç',
  }) : onBack = null,
       caption = null,
       captionSemanticsLabel = null;

  final String title;

  /// Back action; defaults to `Navigator.maybePop`.
  final VoidCallback? onBack;

  /// Small text on the right, e.g. the display unit or the step "1 / 2".
  final String? caption;

  /// What a screen reader says for [caption], e.g. "Adım 1 / 2".
  final String? captionSemanticsLabel;

  /// Set only by [BirikimTopBar.cancel].
  final VoidCallback? onCancel;
  final String cancelLabel;

  bool get _isCancel => onCancel != null;

  @override
  Size get preferredSize => const Size.fromHeight(BirikimSize.topBar);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final titleStyle = ui(15, FontWeight.w600, c.ink);
    // The screen's heading, and the name TalkBack reads when the route opens.
    Widget heading(Widget text) =>
        Semantics(header: true, namesRoute: true, container: true, child: text);

    final Widget content;
    if (_isCancel) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          // Truly centred on the screen, whatever the width of "Vazgeç".
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 80),
            child: heading(
              Text(
                title,
                style: titleStyle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _TapTarget(
              label: cancelLabel,
              onTap: onCancel!,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(cancelLabel, style: ui(15, FontWeight.w600, c.inkMuted)),
              ),
            ),
          ),
        ],
      );
    } else {
      content = Row(
        spacing: 8,
        children: [
          _TapTarget(
            label: 'Geri',
            onTap: onBack ?? () => Navigator.maybePop(context),
            child: SizedBox.square(
              dimension: BirikimSize.backButton,
              child: Center(child: Text('←', style: ui(22, FontWeight.w400, c.ink))),
            ),
          ),
          Expanded(
            child: heading(
              Text(title, style: titleStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(right: BirikimSpace.fieldGap),
              child: Text(
                caption!,
                style: ui(12, FontWeight.w600, c.inkMuted),
                semanticsLabel: captionSemanticsLabel,
              ),
            ),
        ],
      );
    }

    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: BirikimSize.topBar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: BirikimSpace.fieldGap),
          child: content,
        ),
      ),
    );
  }
}

/// A 44 dp-high tappable area with a button semantics label.
class _TapTarget extends StatelessWidget {
  const _TapTarget({required this.label, required this.onTap, required this.child});

  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: BirikimSize.minTouch),
        child: Center(widthFactor: 1, child: child),
      ),
    ),
  );
}
