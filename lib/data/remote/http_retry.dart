import 'dart:async';
import 'dart:convert';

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
///
/// With [keepPartialBody], a 200 whose connection drops part-way through the
/// body returns the bytes that arrived instead of failing, for a feed whose
/// server closes early (the caller must cope with a cut-off body).
Future<http.Response> getWithRetry(
  http.Client client,
  Uri uri, {
  required String source,
  Map<String, String>? headers,
  RetryPolicy policy = const RetryPolicy(),
  bool keepPartialBody = false,
}) => _withRetry(
  uri,
  source,
  policy,
  () => keepPartialBody
      ? _getKeepingPartial(client, uri, headers)
      : client.get(uri, headers: headers),
);

/// POSTs [json] to [uri] as `application/json`, with the same timeouts and
/// retries as [getWithRetry].
Future<http.Response> postJsonWithRetry(
  http.Client client,
  Uri uri,
  Object json, {
  required String source,
  Map<String, String>? headers,
  RetryPolicy policy = const RetryPolicy(),
}) => _withRetry(
  uri,
  source,
  policy,
  () => client.post(
    uri,
    headers: {...?headers, 'Content-Type': 'application/json'},
    body: jsonEncode(json),
  ),
);

Future<http.Response> _withRetry(
  Uri uri,
  String source,
  RetryPolicy policy,
  Future<http.Response> Function() send,
) async {
  for (var attempt = 0; ; attempt++) {
    http.Response? res;
    http.ClientException error;
    try {
      res = await send().timeout(policy.timeout);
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

Future<http.Response> _getKeepingPartial(
  http.Client client,
  Uri uri,
  Map<String, String>? headers,
) async {
  final req = http.Request('GET', uri);
  if (headers != null) req.headers.addAll(headers);
  final streamed = await client.send(req);
  final bytes = <int>[];
  try {
    await streamed.stream.forEach(bytes.addAll);
  } on http.ClientException {
    if (streamed.statusCode != 200 || bytes.isEmpty) rethrow;
  }
  return http.Response.bytes(
    bytes,
    streamed.statusCode,
    request: req,
    headers: streamed.headers,
    reasonPhrase: streamed.reasonPhrase,
  );
}
