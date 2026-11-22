import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// Flat surface with a 1 dp border (design handoff "Surfaces"): the gain card,
/// chart cards, the stats grid. No shadow. Children are clipped to the
/// rounded corners, so tinted cells and row highlights stay inside.
class BirikimCard extends StatelessWidget {
  const BirikimCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(BirikimSpace.cardPad),
    this.radius = BirikimRadius.card,
    this.color,
    this.borderColor,
  });

  final Widget child;

  /// Inner padding; 16 dp by default, zero for cards made of rows or cells.
  final EdgeInsetsGeometry padding;

  /// 18 dp for content cards, [BirikimRadius.row] for row lists.
  final double radius;

  /// Fill; defaults to `surface`. Use `surfaceHighlight` for summary cards.
  final Color? color;

  /// Outline; defaults to `border`. The deposit summary uses `goldBorder`.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = BorderRadius.circular(radius);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: color ?? c.surface, borderRadius: shape),
      // Painted over the children so tinted cells can't cover the border.
      foregroundDecoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(color: borderColor ?? c.border),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// A card of rows separated by dividers: a holdings group on S2, the
/// transactions on S3, each settings section on S6. Row corners are 16 dp.
class BirikimRowCard extends StatelessWidget {
  const BirikimRowCard({super.key, required this.children});

  /// Usually [BirikimListRow] or [BirikimSettingRow]; they bring their own padding.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => BirikimCard(
    padding: EdgeInsets.zero,
    radius: BirikimRadius.row,
    child: DividedColumn(children: children),
  );
}

/// Stacks [children] full width with a 1 dp `divider` line between them, and
/// after the last one too when [dividerAfterLast] is set (the open
/// allocation list on S2 ends with a line; rows inside a card don't).
class DividedColumn extends StatelessWidget {
  const DividedColumn({super.key, required this.children, this.dividerAfterLast = false});

  final List<Widget> children;
  final bool dividerAfterLast;

  @override
  Widget build(BuildContext context) {
    final line = Container(height: 1, color: context.colors.divider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          children[i],
          if (i < children.length - 1 || dividerAfterLast) line,
        ],
      ],
    );
  }
}
