import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/day.dart';
import '../../domain/models/instrument.dart';

/// Today's prices as the shared cache holds them.
typedef SharedPrices = ({
  Map<String, double> prices,
  Map<String, DateTime> days,
  DateTime updatedAt,
});

/// The shared daily price cache `prices/{YYYY-MM-DD}` (stage 5, US-7.1):
/// every signed-in user merges the prices they fetched today into one
/// document, and others fall back on it when an API is down.
///
/// ```
/// prices/2026-11-27
///   prices:    { "ceyrek": 10480.0, "fund:AFT": 1.234567, ... }
///   days:      { "fund:AFT": "2026-11-26" }   // funds and stocks
///   updatedAt: server time of the last merge
/// ```
///
/// `firestore.rules` checks the same shape. Any signed-in user can write
/// it, so what is read back is checked again: unknown ids and anything
/// that is not a positive price are dropped.
class SharedPriceCache {
  SharedPriceCache(this._db);

  final FirebaseFirestore _db;

  /// Highest number of prices in one day's document; the rules allow the
  /// same, so a write that would grow past it is not sent.
  static const maxPrices = 1000;

  DocumentReference<Map<String, dynamic>> _doc(DateTime day) => _db.doc('prices/${isoDay(day)}');

  /// Merges [prices] into [day]'s document. Completes only once the server
  /// has it; callers don't wait for it.
  Future<void> write(
    Map<String, double> prices,
    DateTime day, {
    Map<String, DateTime?> days = const {},
  }) async {
    final data = encode(prices, days: days);
    if (data == null) return;
    await _doc(day).set(data, SetOptions(merge: true));
  }

  /// [day]'s prices, or null if there are none (or they can't be read).
  Future<SharedPrices?> read(DateTime day, {Duration timeout = const Duration(seconds: 5)}) async {
    final snap = await _doc(day).get().timeout(timeout);
    return decode(snap.data(), now: DateTime.now());
  }

  /// The document fields for a merge, or null if nothing is worth sending.
  static Map<String, Object>? encode(
    Map<String, double> prices, {
    Map<String, DateTime?> days = const {},
  }) {
    final valid = {
      for (final e in prices.entries)
        if (isKnownId(e.key) && e.value.isFinite && e.value > 0) e.key: e.value,
    };
    if (valid.isEmpty || valid.length > maxPrices) return null;
    final validDays = {
      for (final e in days.entries)
        if (valid.containsKey(e.key) && e.value != null) e.key: isoDay(e.value!),
    };
    return {
      'prices': valid,
      if (validDays.isNotEmpty) 'days': validDays,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Reads a document's fields leniently: one bad entry doesn't spoil the
  /// rest. A pending `updatedAt` (written offline) counts as [now].
  static SharedPrices? decode(Map<String, dynamic>? data, {required DateTime now}) {
    final raw = data?['prices'];
    if (raw is! Map) return null;
    final prices = <String, double>{
      for (final e in raw.entries)
        if (e.key is String &&
            isKnownId(e.key as String) &&
            e.value is num &&
            (e.value as num).isFinite &&
            (e.value as num) > 0)
          e.key as String: (e.value as num).toDouble(),
    };
    if (prices.isEmpty) return null;
    final rawDays = data?['days'];
    final days = <String, DateTime>{
      if (rawDays is Map)
        for (final e in rawDays.entries)
          if (prices.containsKey(e.key) && e.value is String && _day.hasMatch(e.value as String))
            e.key as String: parseDay(e.value as String),
    };
    final updatedAt = data?['updatedAt'];
    return (
      prices: prices,
      days: days,
      updatedAt: updatedAt is Timestamp ? updatedAt.toDate() : now,
    );
  }

  /// An id from the fixed catalogue, or a fund or stock with a valid code.
  static bool isKnownId(String id) {
    if (isListedId(id)) {
      final code = id.substring(id.indexOf(':') + 1);
      return code.isNotEmpty && normaliseCode(code) == code;
    }
    try {
      instrumentById(id);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
}
