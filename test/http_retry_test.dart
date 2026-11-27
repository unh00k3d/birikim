// Timeouts and retries of the price requests (getWithRetry).
import 'dart:async';

import 'package:birikim/data/remote/http_retry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const fast = RetryPolicy(timeout: Duration(milliseconds: 50), retries: 1, backoff: Duration.zero);
final uri = Uri.parse('https://example.test/prices');

/// Answers with [answers] in turn; `null` never answers (a hung request).
({MockClient client, List<int> calls}) scripted(List<Object?> answers) {
  final calls = <int>[];
  final client = MockClient((_) {
    final i = calls.length;
    calls.add(i);
    final a = answers[i];
    if (a == null) return Completer<http.Response>().future;
    if (a is Exception) throw a;
    return Future.value(http.Response('ok $i', a as int));
  });
  return (client: client, calls: calls);
}

Future<http.Response> get(MockClient c, {RetryPolicy policy = fast}) =>
    getWithRetry(c, uri, source: 'Test', policy: policy);

void main() {
  test('returns the first 200 without retrying', () async {
    final s = scripted([200]);
    expect((await get(s.client)).body, 'ok 0');
    expect(s.calls, hasLength(1));
  });

  test('retries a server error once', () async {
    final s = scripted([503, 200]);
    expect((await get(s.client)).body, 'ok 1');
    expect(s.calls, hasLength(2));
  });

  test('retries a request that times out', () async {
    final s = scripted([null, 200]);
    expect((await get(s.client)).body, 'ok 1');
    expect(s.calls, hasLength(2));
  });

  test('retries a network error', () async {
    final s = scripted([http.ClientException('Connection reset'), 200]);
    expect((await get(s.client)).body, 'ok 1');
  });

  test('gives up after the last retry', () async {
    final s = scripted([null, null]);
    await expectLater(
      get(s.client),
      throwsA(isA<http.ClientException>().having((e) => e.message, 'message', contains('Test'))),
    );
    expect(s.calls, hasLength(2));
  });

  test('client errors and rate limits fail at once', () async {
    for (final status in [404, 429]) {
      final s = scripted([status, 200]);
      await expectLater(
        get(s.client),
        throwsA(
          isA<http.ClientException>().having((e) => e.message, 'message', 'Test HTTP $status'),
        ),
      );
      expect(s.calls, hasLength(1));
    }
  });

  test('no retries when the policy allows none', () async {
    final s = scripted([500, 200]);
    await expectLater(
      get(s.client, policy: const RetryPolicy(retries: 0, backoff: Duration.zero)),
      throwsA(isA<http.ClientException>()),
    );
    expect(s.calls, hasLength(1));
  });
}
