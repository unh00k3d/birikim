import 'package:flutter/material.dart';

import 'birikim_row.dart';
import '../../core/theme/birikim_theme.dart';

/// Overline label above a card (tokens.json `type.overline`): 11/600,
/// 0.08em tracking, upper case, `inkFaint`. Used for the holding groups on
/// S2 ("ALTIN VE MADENLER" with the group total on the right) and the
/// settings sections on S6.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.trailing,
    this.padding = const EdgeInsets.only(top: 14, bottom: 6),
  });

  /// Written in normal case; upper-cased with Turkish rules (i → İ).
  final String title;

  /// Optional text on the right, e.g. the group total.
  final String? trailing;

  /// 14 above and 6 below on S2; S6 uses 4 on the sides instead.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final style = ui(
      _size,
      FontWeight.w600,
      context.colors.inkFaint,
    ).copyWith(letterSpacing: _size * 0.08);
    // Title and total are one heading node, read in visual order; otherwise
    // the total falls to the enclosing group and is read before the title.
    return Padding(
      padding: padding,
      child: Semantics(
        header: true,
        container: true,
        label: trailing == null
            ? trUpper(title)
            : '${trUpper(title)}\n${unknownSemantics(trailing!) ?? trUpper(trailing!)}',
        excludeSemantics: true,
        child: Row(
          spacing: BirikimSpace.fieldGap,
          children: [
            Expanded(child: Text(trUpper(title), style: style)),
            if (trailing != null) Text(trUpper(trailing!), style: style),
          ],
        ),
      ),
    );
  }
}

const _size = 11.0;

/// Upper-cases Turkish text correctly: `i` → `İ`, `ı` → `I`.
String trUpper(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
