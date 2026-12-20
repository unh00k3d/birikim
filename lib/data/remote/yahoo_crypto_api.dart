import 'dart:convert';

import 'package:http/http.dart' as http;

import 'http_retry.dart';

/// Crypto prices in ₺ from Yahoo Finance's chart endpoint (unofficial,
/// keyless): each coin in USD times Yahoo's own USD/TRY. Only used when
/// CoinGecko can't be reached: some mobile networks reset connections to
/// crypto sites but not to finance.yahoo.com. See docs/07-external-apis.md.
class YahooCryptoApi {
  YahooCryptoApi({http.Client? client, this.policy = const RetryPolicy()})
    : _client = client ?? http.Client();

  static const _base = 'https://query1.finance.yahoo.com/v8/finance/chart/';
  final http.Client _client;
  final RetryPolicy policy;

  /// Coin symbol (e.g. `BTC`) → price in ₺. Coins Yahoo has no price for
  /// are left out; throws if USD/TRY itself can't be read.
  Future<Map<String, double>> fetchPrices(Iterable<String> symbols) async {
    final list = symbols.toList();
    final usdTry = await _price('USDTRY=X');
    if (usdTry == null || usdTry <= 0) throw const FormatException('Yahoo: no USD/TRY');
    final usd = await Future.wait([
      for (final s in list) _price('$s-USD').catchError((Object _) => null),
    ]);
    return {
      for (var i = 0; i < list.length; i++)
        if ((usd[i] ?? 0) > 0) list[i]: usd[i]! * usdTry,
    };
  }

  /// The latest market price of one Yahoo symbol, or null if it has none.
  Future<double?> _price(String symbol) async {
    final uri = Uri.parse('$_base${Uri.encodeComponent(symbol)}')
        .replace(queryParameters: {'range': '1d', 'interval': '1d'});
    final res = await getWithRetry(
      _client,
      uri,
      source: 'Yahoo',
      headers: {'User-Agent': 'Mozilla/5.0'},
      policy: policy,
    );
    final result = ((jsonDecode(res.body) as Map)['chart'] as Map)['result'];
    if (result is! List || result.isEmpty) return null;
    final price = ((result.first as Map)['meta'] as Map)['regularMarketPrice'];
    return price is num ? price.toDouble() : null;
  }
}
