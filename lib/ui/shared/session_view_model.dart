import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../domain/models/app_user.dart';

/// What S1 says once the user has left the app on purpose (S6 sign-out or
/// account deletion), and whether it opens on "Hesap oluştur".
typedef SignedOutNotice = ({String message, bool signUp});

/// App-level auth state. Before Firebase (stages 1–4) the user is always the
/// local user, so the app opens straight into the dashboard.
class SessionViewModel extends ChangeNotifier {
  SessionViewModel(this._auth) {
    _sub = _auth.userChanges().listen((u) {
      user = u;
      initialised = true;
      notifyListeners();
    });
  }

  final AuthRepository _auth;
  late final StreamSubscription<AppUser?> _sub;

  AppUser? user;

  /// False until the first auth state is known (show a splash).
  bool initialised = false;

  bool get signedIn => user != null;

  /// Set just before a sign-out the user asked for; S1 shows it once.
  SignedOutNotice? notice;

  /// [notice], cleared so it isn't shown again.
  SignedOutNotice? takeNotice() {
    final n = notice;
    notice = null;
    return n;
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
