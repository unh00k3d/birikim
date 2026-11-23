// The design prototype's TÜFE series, so tests can check figures against
// the screens in docs/design/screens.
import 'dart:math' as math;

import 'package:birikim/domain/models/tufe_series.dart';

/// Port of the prototype's synthetic TÜFE series (genT): Jan 2024 – Sep 2026.
TufeSeries prototypeTufe() {
  final m = <String, double>{};
  var v = 2139.47;
  for (var i = 0; i < 33; i++) {
    final y = 2024 + i ~/ 12, mo = i % 12 + 1;
    m['$y-${mo.toString().padLeft(2, '0')}'] = (v * 100).round() / 100;
    v *= 1 + math.max(0.0135, 0.034 - i * 0.0007);
  }
  return TufeSeries(m);
}
