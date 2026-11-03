import 'package:flutter/material.dart';

import '../../core/theme/birikim_theme.dart';

/// Temporary scaffold for screens that are not built yet. Lists the user
/// stories (docs/03-user-stories.md) and design screenshots to build from.
/// Delete once every screen is implemented.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.title,
    required this.stories,
    required this.screenshots,
    this.children = const [],
    this.showBack = true,
  });

  final String title;
  final List<String> stories;
  final List<String> screenshots;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: showBack,
        backgroundColor: c.bg,
        title: Text(title, style: ui(15, FontWeight.w600, c.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(BirikimSpace.screenX),
        children: [
          Text('Henüz yapılmadı', style: display(30, c.ink)),
          const SizedBox(height: 12),
          Text('Stories', style: ui(11, FontWeight.w600, c.inkFaint)),
          for (final s in stories) Text('• $s', style: ui(14, FontWeight.w500, c.inkSecondary)),
          const SizedBox(height: 12),
          Text('docs/design/screens/', style: ui(11, FontWeight.w600, c.inkFaint)),
          for (final s in screenshots) Text('• $s', style: ui(14, FontWeight.w500, c.inkSecondary)),
          const SizedBox(height: BirikimSpace.stack),
          ...children,
        ],
      ),
    );
  }
}
