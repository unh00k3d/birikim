import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../shared/count_up_text.dart';
import '../shared/refresh_pulse.dart';

/// "Toplam birikim" and the total in the display unit (US-2.1): the integer
/// part in Newsreader 50, the decimals and unit symbol at 26 in `inkFaint`.
/// Counts up from the previous value, or from 0.82× after a unit switch, and
/// pulses under a [RefreshPulse] while prices refresh.
class TotalHero extends StatelessWidget {
  const TotalHero({super.key, required this.value, required this.unit});

  /// Total already converted to [unit]; null when it can't be converted.
  final double? value;
  final DisplayUnit unit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final big = display(50, c.ink, height: 1.05, ls: -0.025);
    final small = display(26, c.inkFaint);
    final v = value;

    return Padding(
      padding: const EdgeInsets.only(top: _heroTop),
      child: Column(
        spacing: 4,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Toplam birikim',
            style: ui(13, FontWeight.w500, c.inkMuted).copyWith(letterSpacing: 13 * 0.02),
          ),
          Semantics(
            label: f.money(v, unit),
            excludeSemantics: true,
            child: FadeTransition(
              opacity: RefreshPulse.of(context),
              child: v == null
                  ? Text('—', style: big)
                  : CountUpText.builder(
                      value: v,
                      restartKey: unit,
                      builder: (context, shown) {
                        final s = f.n2(shown);
                        final comma = s.lastIndexOf(',');
                        return FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            spacing: _gap,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(s.substring(0, comma), style: big),
                              Text(s.substring(comma), style: small),
                              Text(unit.symbol, style: small),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// Prototype hero values without a token of their own.
const _heroTop = 4.0;
const _gap = 6.0;
