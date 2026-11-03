import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/tufe_series.dart';
import 'inflation_repository.dart';

/// Firestore implementation (stage 5): one shared, read-only document
/// `inflation/tufe`, written monthly by the `tufe.yml` GitHub Action.
class FirestoreInflationRepository implements InflationRepository {
  FirestoreInflationRepository({FirebaseFirestore? firestore})
    : _doc = (firestore ?? FirebaseFirestore.instance).doc('inflation/tufe');

  final DocumentReference<Map<String, dynamic>> _doc;

  @override
  Stream<TufeSeries> watch() => _doc.snapshots().map((s) {
    final months = s.data()?['months'] as Map<String, dynamic>? ?? const {};
    return TufeSeries(months.map((k, v) => MapEntry(k, (v as num).toDouble())));
  });
}
