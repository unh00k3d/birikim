import 'dart:async';
import 'dart:developer';

/// Writes that are started but not awaited. Offline, a Firestore write only
/// completes once it reaches the server, yet the local cache (and so the UI)
/// has it at once; waiting for it left a save hanging until reconnect.
///
/// A write the server rejects later is rolled back in the cache and reported
/// on [errors], so the app can say the save did not stick.
class BackgroundWrites {
  final _errors = StreamController<Object>.broadcast();

  /// One event per rejected write.
  Stream<Object> get errors => _errors.stream;

  /// Starts watching [write] and returns at once. [what] names it in the log.
  void start(String what, Future<void> write) {
    unawaited(
      write.then<void>(
        (_) {},
        onError: (Object e, StackTrace s) {
          log('$what failed', error: e, stackTrace: s);
          if (!_errors.isClosed) _errors.add(e);
        },
      ),
    );
  }

  void dispose() => _errors.close();
}
