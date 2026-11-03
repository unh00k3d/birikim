import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../data/repositories/auth_repository.dart';
import '../shared/placeholder_screen.dart';
import '../shared/session_view_model.dart';

/// S6 — Settings.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionViewModel>();
    // TODO(EPIC 6): build S6 from the design (Görünüm, Veri, Hesap, About) with the confirm sheets for sign-out and account deletion.
    return PlaceholderScreen(
      title: 'S6 · Ayarlar',
      stories: const ['US-6.1 … US-6.5 (EPIC 6)'],
      screenshots: const [
        '14-S6-settings.png',
        '17-confirm-delete-account.png',
        '25-dark-settings.png',
      ],
      children: [
        Text(session.user?.email ?? ''),
        if (AppConfig.hasAuth)
          TextButton(
            onPressed: () async {
              await context.read<AuthRepository>().signOut();
              if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
            },
            child: const Text('Çıkış yap'),
          ),
      ],
    );
  }
}
