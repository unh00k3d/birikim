import 'package:birikim/data/remote/http_retry.dart';
import 'package:birikim/data/remote/yahoo_crypto_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A Yahoo client that always fails, so tests that break CoinGecko never
/// reach the real crypto fallback over the network.
YahooCryptoApi noYahoo() => YahooCryptoApi(
  client: MockClient((_) async => http.Response('', 500)),
  policy: const RetryPolicy(retries: 0, timeout: Duration(milliseconds: 50)),
);
