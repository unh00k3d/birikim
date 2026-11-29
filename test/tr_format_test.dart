import 'package:birikim/core/format/tr_format.dart';
import 'package:birikim/domain/models/display_unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money and percentages use tr-TR formatting', () {
    expect(tl(633669.38), '633.669,38 ₺');
    expect(money(13525.49, DisplayUnit.usd), '13.525,49 \$');
    expect(money(98.86, DisplayUnit.gramGold), '98,86 gr');
    expect(pct(148659.38 / 485010), '+30,7 %');
    expect(pct(-0.0085), '−0,9 %');
    expect(signedMoney(-5442.58, DisplayUnit.tryLira), '−5.442,58 ₺');
  });

  test('a figure and its unit or % are joined by a no-break space', () {
    for (final s in [
      tl(1),
      money(1, DisplayUnit.usd),
      signedMoney(1, DisplayUnit.gramGold),
      pct(0.1),
      share(0.1),
    ]) {
      expect(s, contains(nbsp), reason: s);
      expect(s, isNot(contains(' ')), reason: s);
    }
  });

  test('allocation shares are unsigned', () {
    expect(share(0.2510), '25,1 %');
    expect(share(1), '100,0 %');
    expect(share(0.03945), '3,9 %');
    expect(share(null), '—');
  });

  test('interest rates lead with %', () {
    expect(rate(42), '%42,0');
    expect(rate(47.25), '%47,3');
  });

  test('quantities', () {
    expect(quantity(6, maxDecimals: 0), '6');
    expect(quantity(0.015, maxDecimals: 8), '0,015');
    expect(quantity(15), '15');
  });

  test('parses Turkish number input', () {
    expect(parseNumber('5.650,00'), 5650);
    expect(parseNumber('5650'), 5650);
    expect(parseNumber('5.650'), 5650);
    expect(parseNumber('2,5'), 2.5);
    expect(parseNumber('32.30'), 32.3);
    expect(parseNumber('1.234.567,8'), 1234567.8);
    expect(parseNumber('5.650,00\u00A0₺'), 5650);
    expect(parseNumber(''), isNull);
    expect(parseNumber('abc'), isNull);
  });

  test('dates', () {
    expect(date(DateTime(2026, 10, 21)), '21.10.2026');
    expect(monthName('2026-09'), 'Eylül 2026');
  });
}
