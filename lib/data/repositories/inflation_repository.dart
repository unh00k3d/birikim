import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/tufe_series.dart';

/// Monthly TÜFE index values, shared by all users and read-only in the app.
/// Stored in one document: `inflation/tufe`.
class InflationRepository {
  InflationRepository({FirebaseFirestore? firestore})
      : _doc = (firestore ?? FirebaseFirestore.instance).doc('inflation/tufe');

  final DocumentReference<Map<String, dynamic>> _doc;

  Stream<TufeSeries> watch() => _doc.snapshots().map((s) {
        final months = s.data()?['months'] as Map<String, dynamic>? ?? const {};
        return TufeSeries(months.map((k, v) => MapEntry(k, (v as num).toDouble())));
      });
}
