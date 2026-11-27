import 'dart:convert';

import 'package:http/http.dart' as http;

import 'http_retry.dart';

/// Crypto prices in ₺ from CoinGecko's free public API.
/// See docs/07-external-apis.md.
class CoinGeckoApi {
  CoinGeckoApi({http.Client? client, this.policy = const RetryPolicy()})
    : _client = client ?? http.Client();

  static const _base = 'https://api.coingecko.com/api/v3';
  final http.Client _client;
  final RetryPolicy policy;

  /// CoinGecko id → current price in ₺.
  Future<Map<String, double>> fetchPrices(Iterable<String> ids) async {
    final uri = Uri.parse('$_base/simple/price')
        .replace(queryParameters: {'ids': ids.join(','), 'vs_currencies': 'try'});
    final json = await _get(uri) as Map<String, dynamic>;
    return {
      for (final e in json.entries)
        if ((e.value as Map)['try'] is num) e.key: ((e.value as Map)['try'] as num).toDouble(),
    };
  }

  /// Daily ₺ prices for the last [days] days (free tier: max 365).
  /// Returns `YYYY-MM-DD` → price.
  Future<Map<String, double>> fetchDailyHistory(String id, {int days = 365}) async {
    final uri = Uri.parse('$_base/coins/$id/market_chart')
        .replace(queryParameters: {'vs_currency': 'try', 'days': '$days', 'interval': 'daily'});
    final json = await _get(uri) as Map<String, dynamic>;
    final out = <String, double>{};
    for (final p in json['prices'] as List) {
      final ts = DateTime.fromMillisecondsSinceEpoch((p[0] as num).toInt(), isUtc: true);
      out[ts.toIso8601String().substring(0, 10)] = (p[1] as num).toDouble();
    }
    return out;
  }

  Future<Object?> _get(Uri uri) async {
    final res = await getWithRetry(_client, uri, source: 'CoinGecko', policy: policy);
    return jsonDecode(res.body);
  }
}
