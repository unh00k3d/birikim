import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/format/tr_format.dart';
import '../../domain/models/instrument.dart';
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

  /// TEFAS's `periyod` values: how many months back a price request goes.
  static const periods = [1, 3, 6, 12, 36, 60];

  /// Daily prices of fund [code] for the last [months] (one of [periods]),
  /// zero rows left out. Throws on network or server errors.
  Future<Map<DateTime, double>> fetchHistory(String code, {required int months}) async {
    final res = await postJsonWithRetry(
      _client,
      Uri.parse('$_root/api/funds/fonFiyatBilgiGetir'),
      {'fonKodu': code, 'dil': 'TR', 'periyod': months},
      source: 'TEFAS',
      headers: _headers,
      policy: policy,
    );
    return decodeRows(utf8.decode(res.bodyBytes));
  }

  /// Every fund traded on TEFAS (~1,000), for search.
  Future<List<FundInfo>> fetchFundList() async {
    final res = await postJsonWithRetry(
      _client,
      Uri.parse('$_root/api/funds/fonGetiriBazliBilgiGetir'),
      // The fields the site sends; only fonTipi (YAT = investment funds) and
      // islem (1 = traded on TEFAS) matter here.
      {
        'dil': 'TR',
        'fonTipi': 'YAT',
        'kurucuKodu': null,
        'sfonTurKod': null,
        'fonTurAciklama': null,
        'islem': 1,
        'fonTurKod': null,
        'fonGrubu': null,
        'donemGetiri1a': '1',
        'donemGetiri3a': '1',
        'donemGetiri6a': '1',
        'donemGetiri1y': '1',
        'donemGetiriyb': '1',
        'donemGetiri3y': '1',
        'donemGetiri5y': '1',
        'basTarih': null,
        'bitTarih': null,
        'calismaTipi': 2,
        'getiriOrani': '1',
      },
      source: 'TEFAS',
      headers: _headers,
      policy: policy,
    );
    return decodeFundList(utf8.decode(res.bodyBytes));
  }

  /// Fund list rows; names are title-cased from TEFAS's capitals.
  static List<FundInfo> decodeFundList(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (json['errorCode'] != null) {
      throw FormatException('TEFAS error: ${json['errorMessage'] ?? json['errorCode']}');
    }
    final seen = <String>{};
    return [
      for (final r in (json['resultList'] as List?) ?? const [])
        if ('${(r as Map)['fonKodu'] ?? ''}'.trim() case final code
            when code.isNotEmpty && seen.add(code))
          FundInfo(
            code: code,
            title: titleCaseTr('${r['fonUnvan'] ?? ''}'.trim()),
            category: '${r['fonTurAciklama'] ?? ''}'.trim(),
          ),
    ];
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
