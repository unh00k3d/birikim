import 'dart:convert';

import 'package:flutter/services.dart';

import '../../domain/models/tufe_series.dart';

/// Monthly TÜFE index values, read-only in the app. New months are added by the
/// `tufe.yml` GitHub Action (docs/07-external-apis.md). Implementations:
/// - [AssetInflationRepository] — bundled `assets/data/tufe.json` (stages 1–4)
/// - `FirestoreInflationRepository` — shared doc `inflation/tufe` (stage 5+)
abstract class InflationRepository {
  Stream<TufeSeries> watch();
}

/// Reads the official TCMB series bundled with the app.
class AssetInflationRepository implements InflationRepository {
  AssetInflationRepository({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  Map<String, double>? _months;

  Future<Map<String, double>> _load() async {
    if (_months != null) return _months!;
    final json =
        jsonDecode(await _bundle.loadString('assets/data/tufe.json')) as Map<String, dynamic>;
    return _months = (json['months'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, (v as num).toDouble()),
    );
  }

  @override
  Stream<TufeSeries> watch() => Stream.fromFuture(_load().then(TufeSeries.new));
}
