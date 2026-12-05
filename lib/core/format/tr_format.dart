// tr-TR formatting and parsing helpers (design handoff "Locale").
import 'package:intl/intl.dart';

import '../../domain/models/display_unit.dart';

/// U+2212, the true minus sign used for negative figures.
const minus = '−';

/// U+00A0 between a figure and its unit or `%`, so enlarged text never
/// wraps them apart.
const nbsp = '\u00A0';

final _n0 = NumberFormat('#,##0', 'tr_TR');
final _n1 = NumberFormat('#,##0.0', 'tr_TR');
final _n2 = NumberFormat('#,##0.00', 'tr_TR');
final _n4 = NumberFormat('#,##0.####', 'tr_TR');
final _n8 = NumberFormat('#,##0.########', 'tr_TR');

String _signed(String body, num v) => v < 0 ? '$minus$body' : body;

/// `633.669,38`
String n2(num v) => _signed(_n2.format(v.abs()), v);

/// `633.669`
String n0(num v) => _signed(_n0.format(v.abs()), v);

/// `633.669,38 ₺`
String tl(num v) => '${n2(v)}$nbsp₺';

/// Formats an amount already converted to [unit]: `13.525,49 $`, `98,86 gr`.
String money(num? v, DisplayUnit unit) {
  if (v == null || !v.isFinite) return '—';
  return '${n2(v)}$nbsp${unit.symbol}';
}

/// Signed amount: `+148.659,38 ₺` / `−5.442,58 ₺`.
String signedMoney(num? v, DisplayUnit unit) {
  if (v == null || !v.isFinite) return '—';
  return '${v < 0 ? minus : '+'}${_n2.format(v.abs())}$nbsp${unit.symbol}';
}

/// Fraction → percent with explicit sign: 0.307 → `+30,7 %`, −0.009 → `−0,9 %`.
String pct(num? fraction) {
  if (fraction == null || !fraction.isFinite) return '—';
  final p = fraction * 100;
  return '${p < 0 ? minus : '+'}${_n1.format(p.abs())}$nbsp%';
}

/// Fraction → unsigned share: 0.2510 → `25,1 %` (allocation).
String share(num? fraction) {
  if (fraction == null || !fraction.isFinite) return '—';
  return '${_signed(_n1.format((fraction * 100).abs()), fraction)}$nbsp%';
}

final _n6 = NumberFormat('#,##0.00####', 'tr_TR');

/// A unit price with up to [decimals] decimals (6 for funds, spec §8.6):
/// `5,139677 ₺`, `10.480,00 ₺`. At least 2 decimals.
String price(num v, {int decimals = 2}) =>
    decimals <= 2 ? tl(v) : '${_signed(_n6.format(v.abs()), v)}$nbsp₺';

/// [price] without the ₺, to prefill an input: `5,139677`, `10.480,00`.
String priceInput(num v, {int decimals = 2}) =>
    decimals <= 2 ? n2(v) : _signed(_n6.format(v.abs()), v);

/// Annual interest rate, Turkish style with a leading sign: 42 → `%42,0`.
String rate(num v) => '%${_signed(_n1.format(v.abs()), v)}';

/// Quantity with up to [maxDecimals] decimals: whole coins 0, crypto 8, others 4.
String quantity(num v, {int maxDecimals = 4}) {
  final f = switch (maxDecimals) {
    0 => _n0,
    2 => _n2,
    8 => _n8,
    _ => _n4,
  };
  return _signed(f.format(v.abs()), v);
}

/// `21.10.2026`
String date(DateTime d) => DateFormat('dd.MM.yyyy').format(d);

/// `14:02`
String time(DateTime d) => DateFormat('HH:mm').format(d);

/// `20.10.2026 18:40`
String dateTime(DateTime d) => '${date(d)} ${time(d)}';

const _months = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// `2026-09` → `Eylül 2026`
String monthName(String yyyyMm) {
  final parts = yyyyMm.split('-');
  return '${_months[int.parse(parts[1]) - 1]} ${parts[0]}';
}

/// Abbreviations kept in capitals when title-casing fund names.
const _keepCaps = {
  'TL',
  'USD',
  'EUR',
  'ABD',
  'BIST',
  'PYŞ',
  'BYF',
  'ESG',
  'OKS',
  'BES',
  'KKM',
  'A.Ş.',
  'HSBC',
  'QNB',
  'ICBC',
  'ING',
  'TEB',
  'ZKB',
  'YKB',
  'GYO',
  'GYF',
  'GSYF',
  'OYAK',
  'TFKB',
  'S&P',
  'ETF',
  'BRIC',
  'MD',
  'BV',
  'BBVA',
  'BİST',
  'MT',
  'TTF',
  'FMV',
  'DMR',
  'MAB',
  'TED',
  'TEV',
  'OIC',
  'COMCEC',
  'İSEDAK',
};

/// English words and brand names in fund names, lower-cased with English
/// rules (I → i).
const _englishWords = {
  'CAPITAL',
  'INVEST',
  'INVESTMENT',
  'ASSET',
  'MANAGEMENT',
  'INTERNATIONAL',
  'PRIVATE',
  'FINANCE',
  'BLOCKCHAIN',
  'FINTECH',
  'PIE',
  'TRIVE',
};

/// Joining words written in lower case inside a name.
const _lowerWords = {'ve', 'ile', 'veya'};

String _upperTr(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

const _frontVowels = 'EİÖÜ', _vowels = 'AEIİOÖUÜ';

/// One capitalised word in lower case with Turkish rules. TEFAS often types
/// an ASCII I where the letter is i ("DEĞIŞKEN", "SEPETI"), so in a word
/// without any İ an I after a front vowel (e, i, ö, ü) is read as i, by
/// vowel harmony; elsewhere it is ı ("KISA", "IŞIK").
String _lowerWordTr(String w) {
  if (w.contains('İ')) return w.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
  final out = StringBuffer();
  var front = false; // the nearest vowel so far is a front vowel
  for (final ch in w.split('')) {
    var c = ch;
    if (ch == 'I') c = front ? 'İ' : 'ı';
    if (_vowels.contains(c) || c == 'ı') front = _frontVowels.contains(c);
    out.write(c == 'İ' ? 'i' : c.toLowerCase());
  }
  return out.toString();
}

/// "KUVEYT TÜRK PORTFÖY PARA PİYASASI (TL) FONU" → "Kuveyt Türk Portföy Para
/// Piyasası (TL) Fonu", with Turkish I/İ rules. Known abbreviations stay in
/// capitals and "ve" / "ile" in lower case; names that aren't all capitals
/// are left alone. Each word keeps its first letter as written, so "INVEO"
/// stays "Inveo" and "İŞ" "İş".
String titleCaseTr(String s) {
  if (s != _upperTr(s)) return s;
  var first = true;
  return s.replaceAllMapped(RegExp(r'[^\s()\-/]+'), (m) {
    final w = m[0]!;
    final isFirst = first;
    first = false;
    if (_keepCaps.contains(w) || _keepCaps.contains(w.replaceAll(RegExp(r'[,.]$'), ''))) {
      return w;
    }
    final lower = _englishWords.contains(w) ? w.toLowerCase() : _lowerWordTr(w);
    if (!isFirst && _lowerWords.contains(lower)) return lower;
    return '${w.substring(0, 1)}${lower.substring(1)}';
  });
}

final _thousandsOnly = RegExp(r'^\d{1,3}(\.\d{3})+$');

/// Parses Turkish-formatted user input. Comma is the decimal separator; dots
/// are thousands separators when a comma is present or the input looks like
/// `d.ddd`. Otherwise a lone dot is read as a decimal point. Returns null for
/// anything that isn't a number.
double? parseNumber(String input) {
  var s = input.trim().replaceAll(' ', '').replaceAll(nbsp, '').replaceAll('₺', '');
  if (s.isEmpty) return null;
  if (s.contains(',')) {
    s = s.replaceAll('.', '').replaceAll(',', '.');
  } else if (_thousandsOnly.hasMatch(s)) {
    s = s.replaceAll('.', '');
  }
  return double.tryParse(s);
}
