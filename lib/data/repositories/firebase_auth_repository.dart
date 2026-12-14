import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../domain/models/app_user.dart';
import 'auth_repository.dart';

/// Firebase Auth implementation (stage 5).
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Firebase's userChanges, not authStateChanges: it also fires when the
  /// profile changes, so the name set right after sign-up reaches S6.
  @override
  Stream<AppUser?> userChanges() => _auth.userChanges().map(
    (u) => u == null
        ? null
        : AppUser(
            uid: u.uid,
            displayName: u.displayName ?? '',
            email: u.email ?? '',
            hasPassword: u.providerData.any((p) => p.providerId == 'password'),
          ),
  );

  @override
  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  @override
  Future<void> signUp(String name, String email, String password) async {
    final cred = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    await cred.user!.updateDisplayName(name);
    await _db.doc('users/${cred.user!.uid}').set({
      'displayName': name,
      'email': email,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Google sign-in with Android's own account picker (google_sign_in), then
  /// Firebase with the Google ID token. Firebase's browser flow failed in
  /// privacy browsers such as Brave ("missing initial state"). Needs the
  /// SHA-1 in the Firebase console; the web client ID comes from
  /// google-services.json. Closing the picker is not an error: S1 just stays.
  @override
  Future<void> signInWithGoogle() async {
    final GoogleSignInAccount account;
    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize());
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (_cancelled.contains(e.code)) return;
      rethrow;
    }
    final cred = await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: account.authentication.idToken),
    );
    final user = cred.user!;
    if (cred.additionalUserInfo?.isNewUser ?? false) {
      await _db.doc('users/${user.uid}').set({
        'displayName': user.displayName ?? '',
        'email': user.email ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  static const _cancelled = {
    GoogleSignInExceptionCode.canceled,
    GoogleSignInExceptionCode.interrupted,
  };

  /// google_sign_in must be initialised once before any other call.
  static Future<void>? _googleReady;

  @override
  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email);

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    // Forget the Google account too, so the picker shows again next time.
    if (_googleReady != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } on Exception {
        // Firebase is already signed out; that is what matters.
      }
    }
  }

  /// Firebase asks for a new sign-in before deleting an account whose last
  /// sign-in is more than about five minutes old; checked a little earlier,
  /// so the user's data is not deleted while the account stays.
  @override
  Future<void> ensureRecentSignIn() async {
    final at = _auth.currentUser?.metadata.lastSignInTime;
    if (at == null || DateTime.now().difference(at) > recentSignIn) {
      throw FirebaseAuthException(code: 'requires-recent-login');
    }
  }

  static const recentSignIn = Duration(minutes: 4);

  /// May still throw `requires-recent-login`.
  @override
  Future<void> deleteAccount() => _auth.currentUser!.delete();
}

/// Maps FirebaseAuthException codes to the S1 copy from the design handoff.
///
/// With email enumeration protection on (the default for new Firebase
/// projects) sign-in never says whether the account exists: an unknown
/// email and a wrong password both come back as `invalid-credential`, so
/// that gets one message for both. `user-not-found` and `wrong-password`
/// only arrive when the protection is turned off.
String authErrorMessage(Object e) {
  final code = e is FirebaseAuthException ? e.code : '';
  return switch (code) {
    'invalid-email' => 'Geçerli bir e-posta adresi girin.',
    'weak-password' => 'Şifre en az 6 karakter olmalı.',
    'user-not-found' => 'Bu e-posta ile kayıtlı bir hesap yok.',
    'wrong-password' => 'Şifre hatalı. Tekrar deneyin veya şifrenizi sıfırlayın.',
    'invalid-credential' ||
    'INVALID_LOGIN_CREDENTIALS' => 'E-posta veya şifre hatalı. Tekrar deneyin.',
    'email-already-in-use' => 'Bu e-posta ile zaten bir hesap var. Giriş yapmayı deneyin.',
    'network-request-failed' =>
      'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin.',
    'too-many-requests' => 'Çok fazla deneme yapıldı. Lütfen biraz sonra tekrar deneyin.',
    'account-exists-with-different-credential' =>
      'Bu e-posta ile şifreli bir hesap var. E-posta ve şifrenizle giriş yapın.',
    'requires-recent-login' =>
      'Güvenlik için çıkış yapıp yeniden giriş yapın, sonra tekrar deneyin.',
    _ => 'Bir hata oluştu. Lütfen tekrar deneyin.',
  };
}
