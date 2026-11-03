import 'day.dart';

/// Monthly TÜFE index values, `YYYY-MM` → index (spec §8.3).
class TufeSeries {
  TufeSeries(Map<String, double> months)
    : months = Map.unmodifiable(
        Map.fromEntries(months.entries.toList()..sort((a, b) => a.key.compareTo(b.key))),
      );

  static final empty = TufeSeries(const {});

  final Map<String, double> months;

  bool get isEmpty => months.isEmpty;
  String? get firstMonth => isEmpty ? null : months.keys.first;
  String? get latestMonth => isEmpty ? null : months.keys.last;

  /// Factor that restates ₺ from [date]'s month into the latest month's money.
  ///
  /// - before the first month → null (real figures unavailable)
  /// - after the latest month → latest month is used (factor 1)
  /// - a gap in the series → nearest earlier month
  double? deflator(DateTime date) {
    if (isEmpty) return null;
    var m = monthKey(date);
    if (m.compareTo(firstMonth!) < 0) return null;
    if (m.compareTo(latestMonth!) > 0) m = latestMonth!;
    final base = months[m] ?? months.entries.lastWhere((e) => e.key.compareTo(m) <= 0).value;
    return months[latestMonth!]! / base;
  }
}
