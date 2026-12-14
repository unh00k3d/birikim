import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/firebase_auth_repository.dart' show authErrorMessage;

enum AuthMode { signIn, signUp, forgot }

/// S1 form state. Validation copy comes from the design handoff.
class AuthViewModel extends ChangeNotifier {
  /// [info] and [mode] carry the message S1 opens with after a sign-out or
  /// an account deletion.
  AuthViewModel(this._auth, {this.info, this.mode = AuthMode.signIn});

  final AuthRepository _auth;

  AuthMode mode;
  bool busy = false;

  /// The message in the S1 error box: the first validation error or the
  /// Turkish text for a failed sign-in (US-1.5). Cleared when a field is
  /// edited, as the old message no longer fits.
  String? error;

  /// Counts failed submits, so the error box reacts (shake, haptic,
  /// announcement) also when the message is the same as last time.
  int errorCount = 0;

  String _name = '', _email = '', _password = '', _passwordRepeat = '';
  String get name => _name;
  String get email => _email;
  String get password => _password;
  String get passwordRepeat => _passwordRepeat;
  set name(String v) => _edit(() => _name = v);
  set email(String v) => _edit(() => _email = v);
  set password(String v) => _edit(() => _password = v);
  set passwordRepeat(String v) => _edit(() => _passwordRepeat = v);

  void _edit(void Function() change) {
    change();
    if (error == null) return;
    error = null;
    notifyListeners();
  }

  /// Success message, e.g. after sending a reset email or signing out.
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
    final invalid = validate();
    info = null;
    if (invalid != null) {
      error = invalid;
      errorCount++;
      return notifyListeners();
    }
    await _run(() async {
      switch (mode) {
        case AuthMode.signIn:
          await _auth.signIn(email.trim(), password);
        case AuthMode.signUp:
          await _auth.signUp(name.trim(), email.trim(), password);
        case AuthMode.forgot:
          await _auth.sendPasswordReset(email.trim());
          info = '${email.trim()} adresine şifre sıfırlama bağlantısı gönderildi.';
      }
    });
  }

  Future<void> signInWithGoogle() => _run(_auth.signInWithGoogle);

  Future<void> _run(Future<void> Function() action) async {
    // The last error stays up during a retry, so the form doesn't jump.
    busy = true;
    notifyListeners();
    try {
      await action();
      error = null;
    } catch (e) {
      error = authErrorMessage(e);
      errorCount++;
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
