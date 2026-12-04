import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/price_snapshot.dart';
import 'http_retry.dart';

/// Fund prices (NAV) from TEFAS's JSON endpoints, the ones its own site
/// uses. See docs/07-external-apis.md.
class TefasApi {
  TefasApi({http.Client? client, this.policy = const RetryPolicy()})
    : _client = client ?? http.Client();

  static const _root = 'https://www.tefas.gov.tr';
  static const _headers = {'Referer': '$_root/', 'Origin': _root, 'User-Agent': 'Birikim/1.0'};

  final http.Client _client;
  final RetryPolicy policy;

  /// The latest published price of fund [code], or null if TEFAS has no
  /// such fund. Throws on network or server errors.
  Future<ListedPrice?> fetchLatest(String code) async {
    final res = await postJsonWithRetry(
      _client,
      Uri.parse('$_root/api/funds/fonFiyatBilgiGetir'),
      {'fonKodu': code, 'dil': 'TR', 'periyod': 1}, // last month, one row a business day
      source: 'TEFAS',
      headers: _headers,
      policy: policy,
    );
    return latestOf(decodeRows(utf8.decode(res.bodyBytes)));
  }

  /// `resultList` rows as day → price. Rows with price 0 are left out: TEFAS
  /// lists today with 0 until the fund publishes, and 0 is not a price.
  static Map<DateTime, double> decodeRows(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['errorCode'] != null) {
      throw FormatException('TEFAS error: ${json['errorMessage'] ?? json['errorCode']}');
    }
    final out = <DateTime, double>{};
    for (final r in (json['resultList'] as List?) ?? const []) {
      final row = r as Map<String, dynamic>;
      final price = (row['fiyat'] as num?)?.toDouble() ?? 0;
      final day = DateTime.tryParse('${row['tarih']}'.split('T').first);
      if (price > 0 && day != null) out[DateTime.utc(day.year, day.month, day.day)] = price;
    }
    return out;
  }

  /// The newest row, or null when there are none.
  static ListedPrice? latestOf(Map<DateTime, double> rows) {
    if (rows.isEmpty) return null;
    final day = rows.keys.reduce((a, b) => a.isAfter(b) ? a : b);
    return ListedPrice(rows[day]!, day);
  }
}
