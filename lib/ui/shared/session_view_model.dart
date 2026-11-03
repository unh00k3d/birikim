import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../domain/models/app_user.dart';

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

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
