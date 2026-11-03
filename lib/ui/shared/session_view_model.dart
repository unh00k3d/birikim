import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';

/// App-level auth state. AuthGate shows S1 or S2 based on [user].
class SessionViewModel extends ChangeNotifier {
  SessionViewModel(this._auth) {
    _sub = _auth.authStateChanges().listen((u) {
      user = u;
      initialised = true;
      notifyListeners();
    });
  }

  final AuthRepository _auth;
  late final StreamSubscription<User?> _sub;

  User? user;

  /// False until Firebase reports the first auth state (show a splash).
  bool initialised = false;

  bool get signedIn => user != null;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
