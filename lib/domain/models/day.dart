/// Calendar-day helpers. Dates are stored as `YYYY-MM-DD` strings so they are
/// independent of time zones.
DateTime dayOnly(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]);
}

/// `YYYY-MM`, the key of the TÜFE series.
String monthKey(DateTime d) => isoDay(d).substring(0, 7);

int daysBetween(DateTime from, DateTime to) =>
    dayOnly(to).difference(dayOnly(from)).inDays;
