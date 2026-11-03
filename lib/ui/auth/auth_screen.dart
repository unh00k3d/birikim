import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../shared/placeholder_screen.dart';
import 'auth_view_model.dart';

/// S1 — Welcome / Sign in / Sign up / Forgot password.
class AuthScreen extends StatelessWidget {
  const AuthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    // TODO(US-1.1..1.5): build S1 from the design. The ViewModel already
    // handles modes, validation, Firebase calls and error copy.
    return PlaceholderScreen(
      title: 'S1 · Giriş',
      showBack: false,
      stories: const [
        'US-1.1 Sign up',
        'US-1.2 Sign in',
        'US-1.3 Google',
        'US-1.4 Forgot password',
        'US-1.5 Auth errors',
      ],
      screenshots: const [
        '01-S1-signin.png',
        '02-S1-signup.png',
        '03-S1-signin-error.png',
        '20-dark-signup.png',
      ],
      children: [
        TextField(
          decoration: const InputDecoration(labelText: 'E-posta'),
          onChanged: (v) => vm.email = v,
        ),
        TextField(
          decoration: const InputDecoration(labelText: 'Şifre'),
          obscureText: true,
          onChanged: (v) => vm.password = v,
        ),
        if (vm.error != null) Text(vm.error!),
        FilledButton(onPressed: vm.busy ? null : vm.submit, child: const Text('Giriş yap')),
      ],
    );
  }
}
