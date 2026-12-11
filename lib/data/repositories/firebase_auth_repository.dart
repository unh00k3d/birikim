import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/models/app_user.dart';
import 'auth_repository.dart';

/// Firebase Auth implementation (stage 5).
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Stream<AppUser?> userChanges() => _auth.authStateChanges().map(
    (u) => u == null
        ? null
        : AppUser(uid: u.uid, displayName: u.displayName ?? '', email: u.email ?? ''),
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

  /// Google sign-in through Firebase's own provider flow (no google_sign_in
  /// package needed). Requires the SHA-1 fingerprint in the Firebase console.
  @override
  Future<void> signInWithGoogle() async {
    final cred = await _auth.signInWithProvider(GoogleAuthProvider());
    final user = cred.user!;
    if (cred.additionalUserInfo?.isNewUser ?? false) {
      await _db.doc('users/${user.uid}').set({
        'displayName': user.displayName ?? '',
        'email': user.email ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Future<void> sendPasswordReset(String email) => _auth.sendPasswordResetEmail(email: email);

  @override
  Future<void> signOut() => _auth.signOut();

  /// May throw `requires-recent-login`.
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
    _ => 'Bir hata oluştu. Lütfen tekrar deneyin.',
  };
}
