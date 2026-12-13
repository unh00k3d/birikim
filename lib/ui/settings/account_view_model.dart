import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/firebase_auth_repository.dart' show authErrorMessage;
import '../../data/repositories/portfolio_repository.dart';
import '../../domain/models/app_user.dart';
import '../shared/session_view_model.dart';

/// S6 › Hesap: change password, sign out, delete the account (US-6.4, 6.5).
///
/// Each action answers with the Turkish text for a toast, or null when the
/// user leaves the app (S1 then shows [SessionViewModel.notice]).
class AccountViewModel extends ChangeNotifier {
  AccountViewModel({
    required this._auth,
    required this._portfolio,
    required this._session,
    required this._isOffline,
  });

  final AuthRepository _auth;
  final PortfolioRepository _portfolio;
  final SessionViewModel _session;
  final bool Function() _isOffline;

  AppUser get user => _session.user ?? AppUser.local;

  /// An action is under way; the rows take no taps meanwhile.
  bool busy = false;

  static const signedOutMessage = 'Çıkış yapıldı.';
  static const deletedMessage = 'Hesabınız ve tüm verileriniz silindi.';
  static const offlineMessage =
      'İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin.';

  /// "Şifre değiştir": Firebase mails a link to set a new password.
  Future<({String message, bool ok})> sendPasswordReset() async {
    final email = user.email;
    final error = await _run(() => _auth.sendPasswordReset(email));
    return error == null
        ? (message: 'Şifre sıfırlama bağlantısı $email adresine gönderildi.', ok: true)
        : (message: error, ok: false);
  }

  /// Null once signed out, else why it failed.
  Future<String?> signOut() => _leave((message: signedOutMessage, signUp: false), _auth.signOut);

  /// Deletes the portfolio, then the account. Nothing is deleted when the
  /// account couldn't go too: offline, or the last sign-in is too old
  /// (`requires-recent-login`).
  Future<String?> deleteAccount() {
    if (_isOffline()) return Future.value(offlineMessage);
    final uid = user.uid;
    return _leave((message: deletedMessage, signUp: true), () async {
      await _auth.ensureRecentSignIn();
      await _portfolio.deleteAllUserData(uid);
      await _auth.deleteAccount();
    });
  }

  Future<String?> _leave(SignedOutNotice notice, Future<void> Function() action) async {
    _session.notice = notice;
    final error = await _run(action);
    if (error != null) _session.notice = null;
    return error;
  }

  Future<String?> _run(Future<void> Function() action) async {
    busy = true;
    notifyListeners();
    try {
      await action();
      return null;
    } catch (e) {
      return authErrorMessage(e);
    } finally {
      busy = false;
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
