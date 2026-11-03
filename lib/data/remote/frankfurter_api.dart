import 'dart:convert';

import 'package:http/http.dart' as http;

/// Historical FX rates (ECB reference rates) from Frankfurter. Free, keyless.
/// Used only for chart history; live FX comes from Truncgil.
class FrankfurterApi {
  FrankfurterApi({http.Client? client}) : _client = client ?? http.Client();

  static const _base = 'https://api.frankfurter.dev/v1';
  final http.Client _client;

  /// `YYYY-MM-DD` → ₺ per 1 unit of [currency] (USD, EUR, GBP), business days only.
  Future<Map<String, double>> fetchDailyHistory(
      String currency, DateTime from, DateTime to) async {
    String d(DateTime x) => x.toIso8601String().substring(0, 10);
    final uri = Uri.parse('$_base/${d(from)}..${d(to)}')
        .replace(queryParameters: {'base': currency, 'symbols': 'TRY'});
    final res = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw http.ClientException('Frankfurter HTTP ${res.statusCode}', uri);
    }
    final rates = (jsonDecode(res.body) as Map<String, dynamic>)['rates'] as Map<String, dynamic>;
    return {
      for (final e in rates.entries) e.key: ((e.value as Map)['TRY'] as num).toDouble(),
    };
  }
}
