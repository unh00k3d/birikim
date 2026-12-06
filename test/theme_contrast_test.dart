import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// WCAG contrast ratio of [a] on [b].
double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('light inkFaint meets AA for small text on paper and surface', () {
    const c = BirikimColors.light;
    expect(_contrast(c.inkFaint, c.bg), greaterThanOrEqualTo(4.5));
    expect(_contrast(c.inkFaint, c.surface), greaterThanOrEqualTo(4.5));
  });

  test('dark text meets AA for small text on paper, cards and tinted cells', () {
    const c = BirikimColors.dark;
    final inks = {
      'ink': c.ink,
      'inkSecondary': c.inkSecondary,
      'inkMuted': c.inkMuted,
      'inkFaint': c.inkFaint,
    };
    final grounds = {'bg': c.bg, 'surface': c.surface, 'surfaceHighlight': c.surfaceHighlight};
    for (final ink in inks.entries) {
      for (final ground in grounds.entries) {
        expect(
          _contrast(ink.value, ground.value),
          greaterThanOrEqualTo(4.5),
          reason: '${ink.key} on ${ground.key}',
        );
      }
    }
  });

  test('dark inkFaint stays fainter than inkMuted', () {
    const c = BirikimColors.dark;
    expect(c.inkFaint.computeLuminance(), lessThan(c.inkMuted.computeLuminance()));
  });

  test('gain colour follows the figure as shown', () {
    for (final c in [BirikimColors.light, BirikimColors.dark]) {
      // Float noise reads +0,00, so it isn't coloured as a loss.
      expect(c.gain(-1e-13), c.positive);
      expect(c.gain(0), c.positive);
      expect(c.gain(-0.005), c.negative); // −0,01
      expect(c.gain(-12.5), c.negative);
      expect(c.gain(null), c.inkFaint);
      // A fraction shown as a percent: −0,4 % is a loss, −0,04 % reads +0,0 %.
      expect(c.gain(-0.004, decimals: 3), c.negative);
      expect(c.gain(-0.0004, decimals: 3), c.positive);
    }
  });
}
