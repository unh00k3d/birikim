import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/auth_repository.dart';
import '../shared/session_view_model.dart';
import 'auth_screen.dart';
import 'auth_view_model.dart';

/// Picks the first screen from the session: a blank screen until the
/// saved session is known (never a flash of S1), S1 when signed out, and
/// [home] (the dashboard) when signed in. Without Firebase the local user is
/// always signed in, so the app opens on [home].
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionViewModel>();
    if (!session.initialised) return const Scaffold(body: SizedBox.shrink());
    if (session.signedIn) return home;
    return ChangeNotifierProvider(
      create: (c) {
        final notice = c.read<SessionViewModel>().takeNotice();
        return AuthViewModel(
          c.read<AuthRepository>(),
          info: notice?.message,
          mode: notice != null && notice.signUp ? AuthMode.signUp : AuthMode.signIn,
        );
      },
      child: const AuthScreen(),
    );
  }
}
