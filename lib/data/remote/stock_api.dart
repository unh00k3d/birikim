import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/price_snapshot.dart';
import 'http_retry.dart';

/// Borsa İstanbul daily closing prices from İş Yatırım's public data
/// endpoint. See docs/07-external-apis.md.
class StockApi {
  StockApi({http.Client? client, this.policy = const RetryPolicy(), DateTime Function()? now})
    : _client = client ?? http.Client(),
      _now = now ?? DateTime.now;

  static const _url =
      'https://www.isyatirim.com.tr/_layouts/15/Isyatirim.Website/Common/Data.aspx/HisseTekil';

  /// Days looked back for the last close: long enough for a bayram holiday
  /// plus the weekends around it.
  static const lookback = Duration(days: 14);

  final http.Client _client;
  final RetryPolicy policy;
  final DateTime Function() _now;

  /// The last closing price of [ticker], or null if no such share traded in
  /// the last [lookback] (an unknown ticker). Throws on network or server
  /// errors.
  Future<ListedPrice?> fetchLatest(String ticker) async {
    final today = _now();
    return latestOf(await fetchHistory(ticker, today.subtract(lookback), today));
  }

  /// Longest date range of one history request: İş Yatırım answers at
  /// most ~1,400 rows, so longer ranges are split.
  static const maxChunk = Duration(days: 730);

  /// Daily closes of [ticker] from [from] to [to] (inclusive), in one
  /// request; keep the range within [maxChunk]. Throws on network or
  /// server errors.
  Future<Map<DateTime, double>> fetchHistory(String ticker, DateTime from, DateTime to) async {
    final uri = Uri.parse(_url)
        .replace(queryParameters: {'hisse': ticker, 'startdate': _day(from), 'enddate': _day(to)});
    final res = await getWithRetry(
      _client,
      uri,
      source: 'İş Yatırım',
      headers: const {'User-Agent': 'Birikim/1.0'},
      policy: policy,
    );
    return decodeRows(utf8.decode(res.bodyBytes));
  }

  /// `value` rows as day → closing price; rows without a close are left out.
  static Map<DateTime, double> decodeRows(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['ok'] != true) {
      throw FormatException('İş Yatırım error: ${json['errorDescription'] ?? 'refused'}');
    }
    final out = <DateTime, double>{};
    for (final r in (json['value'] as List?) ?? const []) {
      final row = r as Map<String, dynamic>;
      final close = (row['HGDG_KAPANIS'] as num?)?.toDouble() ?? 0;
      final parts = '${row['HGDG_TARIH']}'.split('-'); // dd-MM-yyyy
      if (close <= 0 || parts.length != 3) continue;
      final (d, m, y) = (int.tryParse(parts[0]), int.tryParse(parts[1]), int.tryParse(parts[2]));
      if (d == null || m == null || y == null) continue;
      out[DateTime.utc(y, m, d)] = close;
    }
    return out;
  }

  /// The newest row, or null when there are none.
  static ListedPrice? latestOf(Map<DateTime, double> rows) {
    if (rows.isEmpty) return null;
    final day = rows.keys.reduce((a, b) => a.isAfter(b) ? a : b);
    return ListedPrice(rows[day]!, day);
  }

  static String _day(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
}
