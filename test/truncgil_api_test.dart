import 'dart:async';

import 'package:birikim/data/remote/truncgil_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _feed =
    '{"Update_Date":"2026-11-20 22:52:01",'
    '"USD":{"Buying":50.5,"Type":"Currency","Selling":50.6,"Change":0.19},'
    '"GRA":{"Buying":5800,"Type":"Gold","Selling":5810,"Change":0.1}}';

TruncgilApi _api(String body) =>
    TruncgilApi(client: MockClient((_) async => http.Response(body, 200)));

void main() {
  test('reads a well-formed feed', () async {
    final r = await _api(_feed).fetchToday();
    expect(r.prices['USD'], closeTo(50.55, 1e-9));
    expect(r.prices['GRA'], 5805);
    expect(r.updatedAt, DateTime(2026, 11, 20, 22, 52, 1));
  });

  test('reads a feed served without its final brace', () async {
    final cut = _feed.substring(0, _feed.length - 1);
    final r = await _api(cut).fetchToday();
    expect(r.prices['USD'], closeTo(50.55, 1e-9));
    expect(r.prices['GRA'], 5805);
  });

  test('drops an entry cut off mid-value and keeps the rest', () async {
    final cut = '${_feed.substring(0, _feed.length - 1)},"PAL":{"Buying":1451.16,"Selling"';
    final r = await _api(cut).fetchToday();
    expect(r.prices['USD'], closeTo(50.55, 1e-9));
    expect(r.prices['GRA'], 5805);
    expect(r.prices.containsKey('PAL'), isFalse);
  });

  test('keeps the bytes that arrived when the server closes early', () async {
    final api = TruncgilApi(
      client: MockClient.streaming((req, _) async {
        final half = _feed.substring(0, _feed.length - 20);
        final body = StreamController<List<int>>()
          ..add(half.codeUnits)
          ..addError(http.ClientException('Connection closed while receiving data'))
          ..close();
        return http.StreamedResponse(body.stream, 200, contentLength: _feed.length + 22);
      }),
    );
    final r = await api.fetchToday();
    expect(r.prices['USD'], closeTo(50.55, 1e-9));
    expect(r.prices.containsKey('GRA'), isFalse);
  });

  test('still rejects other malformed bodies', () {
    expect(() => TruncgilApi.decodeFeed('{"USD":{"Buying":'), throwsFormatException);
    expect(() => TruncgilApi.decodeFeed('<html>502</html>'), throwsFormatException);
  });
}
