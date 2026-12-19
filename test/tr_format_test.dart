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

  test('chart axis amounts are whole numbers in the unit', () {
    expect(wholeMoney(654592.6, DisplayUnit.tryLira), '654.593$nbsp₺');
    expect(wholeMoney(13525.49, DisplayUnit.usd), '13.525$nbsp\$');
    expect(wholeMoney(98.86, DisplayUnit.gramGold), '99${nbsp}gr');
    expect(wholeMoney(-1200, DisplayUnit.tryLira), '−1.200$nbsp₺');
    expect(wholeMoney(null, DisplayUnit.tryLira), '—');
  });

  test('allocation shares are unsigned', () {
    expect(share(0.2510), '25,1 %');
    expect(share(1), '100,0 %');
    expect(share(0.03945), '3,9 %');
    expect(share(null), '—');
  });

  test('a share too small to show reads <0,1 %, never 0,0 %', () {
    expect(share(0.0004), '<0,1$nbsp%');
    expect(share(0.0005), '0,1$nbsp%');
    expect(share(0), '0,0$nbsp%');
  });

  test('a percent that rounds to zero takes the sign of its amount', () {
    // A 5 ₺ loss on 485.010 ₺ invested.
    expect(pct(-5 / 485010, signOf: -5), '−0,0$nbsp%');
    expect(pct(-5 / 485010), '+0,0$nbsp%');
    expect(pct(3 / 485010, signOf: 3), '+0,0$nbsp%');
    // Float noise in the amount is not a loss.
    expect(pct(-1e-15, signOf: -1e-13), '+0,0$nbsp%');
    // A percent that doesn't round to zero keeps its own sign.
    expect(pct(-0.0085, signOf: -1), '−0,9$nbsp%');
  });

  test('interest rates lead with %', () {
    expect(rate(42), '%42,0');
    expect(rate(47.25), '%47,3');
  });

  test('money rounds half away from zero, despite float noise', () {
    // 1000 × 5,280645 is stored as 5280.6449999…
    expect(tl(1000 * 5.280645), '5.280,65 ₺');
    expect(n2(1.005), '1,01');
    expect(n2(2.675), '2,68');
    expect(n2(10.235), '10,24');
    expect(n2(1234567.895), '1.234.567,90');
    expect(n2(0.125), '0,13');
    expect(n2(5280.644), '5.280,64');
    expect(n2(-1000 * 5.280645), '−5.280,65');
    expect(n2(-1.005), '−1,01');
    expect(signedMoney(-2.675, DisplayUnit.tryLira), '−2,68 ₺');
    expect(signedMoney(1000 * 5.280645, DisplayUnit.tryLira), '+5.280,65 ₺');
    expect(money(0.125, DisplayUnit.usd), '0,13 \$');
    expect(n0(2.5), '3');
    expect(n0(-2.5), '−3');
    expect(pct(0.00125), '+0,1 %');
    expect(pct(-0.00125), '−0,1 %');
  });

  test('a figure that rounds to zero has no minus sign', () {
    expect(n2(-0.004), '0,00');
    expect(signedMoney(-0.004, DisplayUnit.tryLira), '+0,00 ₺');
    expect(pct(-0.0004), '+0,0 %');
    expect(roundHalfUp(double.nan, 2), isNaN);
  });

  test('input text keeps every stored digit', () {
    expect(inputNumber(5.280645, minDecimals: 2), '5,280645');
    expect(inputNumber(10480, minDecimals: 2), '10.480,00');
    expect(inputNumber(0.12345678), '0,12345678');
    expect(inputNumber(4), '4');
    expect(inputNumber(1000 * 5.280645, minDecimals: 2), '5.280,645');
    expect(parseNumber(inputNumber(1234567.891234, minDecimals: 2)), 1234567.891234);
    // Large values don't show float noise past what a double holds.
    expect(inputNumber(3075543.12, minDecimals: 2), '3.075.543,12');
    expect(inputNumber(1234567.89, minDecimals: 2), '1.234.567,89');
    expect(inputNumber(3080329.47, minDecimals: 2), '3.080.329,47');
    expect(inputNumber(1234567.891234, minDecimals: 2), '1.234.567,891234');
    expect(inputNumber(300000.1, minDecimals: 2), '300.000,10');
    expect(inputNumber(99999999.99, minDecimals: 2), '99.999.999,99');
    expect(inputNumber(-3075543.12, minDecimals: 2), '−3.075.543,12');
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
    expect(time(DateTime(2026, 10, 20, 8, 5)), '08:05');
    expect(shortDateTime(DateTime(2026, 10, 20, 18, 40)), '20.10 18:40');
  });
}
