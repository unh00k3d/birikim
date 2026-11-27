import 'dart:convert';

import 'package:http/http.dart' as http;

import 'http_retry.dart';

/// Live gold and FX prices in ₺ from Truncgil (free, keyless, unofficial).
/// See docs/07-external-apis.md.
class TruncgilApi {
  TruncgilApi({http.Client? client, this.policy = const RetryPolicy()})
    : _client = client ?? http.Client();

  static final _url = Uri.parse('https://finans.truncgil.com/v4/today.json');
  final http.Client _client;
  final RetryPolicy policy;

  /// Returns Truncgil key → mid price (average of Buying and Selling) in ₺,
  /// plus the feed's own update time.
  Future<({Map<String, double> prices, DateTime? updatedAt})> fetchToday() async {
    final res = await getWithRetry(
      _client,
      _url,
      source: 'Truncgil',
      headers: {'User-Agent': 'Birikim/1.0'},
      policy: policy,
      keepPartialBody: true,
    );
    final json = decodeFeed(utf8.decode(res.bodyBytes));
    final prices = <String, double>{};
    json.forEach((key, value) {
      if (value is! Map) return;
      final buy = (value['Buying'] as num?)?.toDouble() ?? 0;
      final sell = (value['Selling'] as num?)?.toDouble() ?? 0;
      final mid = buy > 0 && sell > 0 ? (buy + sell) / 2 : (sell > 0 ? sell : buy);
      if (mid > 0) prices[key] = mid;
    });
    final updated = json['Update_Date'];
    return (
      prices: prices,
      updatedAt: updated is String ? DateTime.tryParse(updated.replaceFirst(' ', 'T')) : null,
    );
  }

  /// The feed is served cut short: its last bytes go missing, sometimes only
  /// the final `}`, sometimes part of the last entry. That would otherwise
  /// fail every gold and FX price. Keep the complete entries and drop the
  /// cut one; a body with no complete entry still throws.
  static Map<String, dynamic> decodeFeed(String body) {
    try {
      return jsonDecode(body) as Map<String, dynamic>;
    } on FormatException {
      final trimmed = body.trimRight();
      if (!trimmed.startsWith('{')) rethrow;
      // Entries are flat objects, so "}," only occurs between top-level
      // entries; the last one marks where the complete part ends.
      final candidates = [
        if (trimmed.endsWith('}')) '$trimmed}',
        if (trimmed.lastIndexOf('},') > 0)
          '${trimmed.substring(0, trimmed.lastIndexOf('},') + 1)}}',
      ];
      for (final c in candidates) {
        try {
          return jsonDecode(c) as Map<String, dynamic>;
        } on FormatException {
          continue;
        }
      }
      rethrow;
    }
  }
}
