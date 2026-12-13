import '../../domain/models/app_user.dart';

/// Authentication (S1, S6 › Hesap). Implementations:
/// - [LocalAuthRepository] — stages without Firebase: always "signed in" locally
/// - `FirebaseAuthRepository` — Firebase Auth (stage 5)
abstract class AuthRepository {
  Stream<AppUser?> userChanges();

  Future<void> signIn(String email, String password);
  Future<void> signUp(String name, String email, String password);
  Future<void> signInWithGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();

  /// Completes when the account may be deleted now. Firebase only deletes
  /// an account shortly after its last sign-in; otherwise this throws
  /// `requires-recent-login`, so nothing is deleted before the account can
  /// go too.
  Future<void> ensureRecentSignIn();

  /// Deletes the account. Delete the user's data first.
  Future<void> deleteAccount();
}

/// No authentication: one local user, nothing to sign in to.
class LocalAuthRepository implements AuthRepository {
  @override
  Stream<AppUser?> userChanges() => Stream.value(AppUser.local);

  @override
  Future<void> signIn(String email, String password) => _unsupported();
  @override
  Future<void> signUp(String name, String email, String password) => _unsupported();
  @override
  Future<void> signInWithGoogle() => _unsupported();
  @override
  Future<void> sendPasswordReset(String email) => _unsupported();
  @override
  Future<void> signOut() => _unsupported();
  @override
  Future<void> ensureRecentSignIn() => _unsupported();
  @override
  Future<void> deleteAccount() => _unsupported();

  Future<void> _unsupported() =>
      Future.error(UnsupportedError('Accounts arrive with Firebase (stage 5).'));
}
