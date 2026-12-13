// An AuthRepository that runs without Firebase: tests decide who is signed
// in, when the saved session is known and how each call ends.
import 'dart:async';

import 'package:birikim/data/repositories/auth_repository.dart';
import 'package:birikim/domain/models/app_user.dart';

class FakeAuthRepository implements AuthRepository {
  /// [restored] is emitted at once as the saved session; pass
  /// [restoreLater] to hold it back until [restore] is called.
  FakeAuthRepository({AppUser? restored, bool restoreLater = false}) {
    if (!restoreLater) _emit(restored);
  }

  final _changes = StreamController<AppUser?>.broadcast(sync: true);

  /// The last state emitted, replayed to new listeners like Firebase does.
  AppUser? _current;
  bool _known = false;

  void _emit(AppUser? user) {
    _current = user;
    _known = true;
    _changes.add(user);
  }

  /// Every call, e.g. `signIn elif@ornek.com`.
  final calls = <String>[];

  /// Thrown by the next sign-in or sign-up instead of succeeding.
  Object? failWith;

  /// When set, sign-in and sign-up wait for it after the user is signed in
  /// (as Firebase does while sign-up writes the profile).
  Completer<void>? afterSignIn;

  /// When set, sign-in and sign-up wait for it before they answer, so tests
  /// can look at the screen while the request is under way.
  Completer<void>? beforeAnswer;

  void restore(AppUser? user) => _emit(user);

  @override
  Stream<AppUser?> userChanges() {
    late final StreamController<AppUser?> out;
    StreamSubscription<AppUser?>? sub;
    out = StreamController<AppUser?>(
      onListen: () {
        if (_known) out.add(_current);
        sub = _changes.stream.listen(out.add);
      },
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  Future<void> _signInAs(String uid, String email, {String name = ''}) async {
    await beforeAnswer?.future;
    final error = failWith;
    failWith = null;
    if (error != null) throw error;
    _emit(AppUser(uid: uid, displayName: name, email: email));
    await afterSignIn?.future;
  }

  @override
  Future<void> signIn(String email, String password) {
    calls.add('signIn $email');
    return _signInAs('uid-$email', email);
  }

  @override
  Future<void> signUp(String name, String email, String password) {
    calls.add('signUp $name $email');
    return _signInAs('uid-$email', email, name: name);
  }

  @override
  Future<void> signInWithGoogle() async => calls.add('google');

  @override
  Future<void> sendPasswordReset(String email) async {
    calls.add('reset $email');
    final e = _takeAccountFailure();
    if (e != null) throw e;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    final e = _takeAccountFailure();
    if (e != null) throw e;
    _emit(null);
  }

  /// Thrown by [ensureRecentSignIn], e.g. `requires-recent-login`.
  Object? staleSignIn;

  /// Thrown by the next sign-out, password reset or account deletion.
  Object? failAccountWith;

  Object? _takeAccountFailure() {
    final e = failAccountWith;
    failAccountWith = null;
    return e;
  }

  @override
  Future<void> ensureRecentSignIn() async {
    calls.add('ensureRecentSignIn');
    if (staleSignIn != null) throw staleSignIn!;
  }

  /// Signs out, as Firebase does once the account is gone.
  @override
  Future<void> deleteAccount() async {
    calls.add('delete');
    final e = _takeAccountFailure();
    if (e != null) throw e;
    _emit(null);
  }
}
