/// The time ranges of the value and price charts (US-2.6, US-3.2).
enum ChartRange {
  month1('1A', 30),
  month3('3A', 90),
  month6('6A', 180),
  year1('1Y', 365),
  all('Tümü', null);

  const ChartRange(this.code, this.days);

  /// Persisted value and button label.
  final String code;

  /// Days back from today; null = since the first transaction.
  final int? days;

  static ChartRange fromCode(String? code) =>
      values.firstWhere((r) => r.code == code, orElse: () => year1);
}
