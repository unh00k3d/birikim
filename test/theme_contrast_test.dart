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
}
