import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/firebase_auth_repository.dart' show authErrorMessage;

enum AuthMode { signIn, signUp, forgot }

/// S1 form state. Validation copy comes from the design handoff.
class AuthViewModel extends ChangeNotifier {
  AuthViewModel(this._auth);

  final AuthRepository _auth;

  AuthMode mode = AuthMode.signIn;
  String name = '', email = '', password = '', passwordRepeat = '';
  bool busy = false;
  String? error;

  /// Success message, e.g. after sending a reset email.
  String? info;

  void setMode(AuthMode m) {
    mode = m;
    error = info = null;
    notifyListeners();
  }

  static final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  String? validate() {
    if (mode == AuthMode.signUp && name.trim().isEmpty) return 'Adınızı girin.';
    if (!_emailRe.hasMatch(email.trim())) return 'Geçerli bir e-posta adresi girin.';
    if (mode == AuthMode.forgot) return null;
    if (password.length < 6) return 'Şifre en az 6 karakter olmalı.';
    if (mode == AuthMode.signUp && password != passwordRepeat) return 'Şifreler eşleşmiyor.';
    return null;
  }

  Future<void> submit() async {
    error = validate();
    info = null;
    if (error != null) return notifyListeners();
    await _run(() async {
      switch (mode) {
        case AuthMode.signIn:
          await _auth.signIn(email.trim(), password);
        case AuthMode.signUp:
          await _auth.signUp(name.trim(), email.trim(), password);
        case AuthMode.forgot:
          await _auth.sendPasswordReset(email.trim());
          info = 'Sıfırlama bağlantısı ${email.trim()} adresine gönderildi.';
      }
    });
  }

  Future<void> signInWithGoogle() => _run(_auth.signInWithGoogle);

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      error = authErrorMessage(e);
    } finally {
      busy = false;
      // A successful sign-in swaps S1 for the dashboard (and disposes this
      // ViewModel) before the call returns, e.g. while sign-up still writes
      // the profile.
      if (!_disposed) notifyListeners();
    }
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
