import 'dart:async';

import 'package:http/http.dart' as http;

/// How long a price request may take and how often it is tried again.
/// The defaults keep a dead source from holding the ↻ spinner for more than
/// about 17 s; tests pass short durations.
class RetryPolicy {
  const RetryPolicy({
    this.timeout = const Duration(seconds: 8),
    this.retries = 1,
    this.backoff = const Duration(seconds: 1),
  });

  /// Limit for one attempt.
  final Duration timeout;

  /// Attempts after the first one.
  final int retries;

  /// Pause before each retry.
  final Duration backoff;
}

/// GETs [uri] and returns the 200 response. Timeouts, network errors and
/// 5xx answers are retried as [policy] says; any other status fails at once
/// (a 429 rate limit would only get longer). Failures throw
/// [http.ClientException] whose message starts with [source].
Future<http.Response> getWithRetry(
  http.Client client,
  Uri uri, {
  required String source,
  Map<String, String>? headers,
  RetryPolicy policy = const RetryPolicy(),
}) async {
  for (var attempt = 0; ; attempt++) {
    http.Response? res;
    http.ClientException error;
    try {
      res = await client.get(uri, headers: headers).timeout(policy.timeout);
      if (res.statusCode == 200) return res;
      error = http.ClientException('$source HTTP ${res.statusCode}', uri);
    } on TimeoutException {
      error = http.ClientException(
        '$source timed out after ${policy.timeout.inMilliseconds} ms',
        uri,
      );
    } on http.ClientException catch (e) {
      error = e;
    }
    final retryable = res == null || res.statusCode >= 500;
    if (!retryable || attempt >= policy.retries) throw error;
    await Future<void>.delayed(policy.backoff);
  }
}
