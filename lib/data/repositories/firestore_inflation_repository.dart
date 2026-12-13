import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/tufe_series.dart';
import 'inflation_repository.dart';

/// Firestore implementation (stage 5): one shared, read-only document
/// `inflation/tufe`, written monthly by the `tufe.yml` GitHub Action.
///
/// The bundled series comes first, so real returns show at once and also
/// before the Action has written the document; months from Firestore are
/// laid over it as they arrive.
class FirestoreInflationRepository implements InflationRepository {
  FirestoreInflationRepository({FirebaseFirestore? firestore, InflationRepository? bundled})
    : _doc = (firestore ?? FirebaseFirestore.instance).doc('inflation/tufe'),
      _bundled = bundled ?? AssetInflationRepository();

  final DocumentReference<Map<String, dynamic>> _doc;
  final InflationRepository _bundled;

  @override
  Stream<TufeSeries> watch() async* {
    TufeSeries base;
    try {
      base = await _bundled.watch().first;
    } catch (_) {
      base = TufeSeries.empty;
    }
    yield base;
    try {
      await for (final s in _doc.snapshots()) {
        yield merge(base, s.data());
      }
    } catch (_) {
      // Not readable (e.g. signed out): the bundled series stays.
    }
  }

  /// [bundled] with the months of the `inflation/tufe` document [data] laid
  /// over it. Entries that are not a positive number are skipped.
  static TufeSeries merge(TufeSeries bundled, Map<String, dynamic>? data) {
    final months = data?['months'];
    if (months is! Map) return bundled;
    return TufeSeries({
      ...bundled.months,
      for (final e in months.entries)
        if (e.key is String &&
            _month.hasMatch(e.key as String) &&
            e.value is num &&
            (e.value as num) > 0)
          e.key as String: (e.value as num).toDouble(),
    });
  }

  static final _month = RegExp(r'^\d{4}-\d{2}$');
}
