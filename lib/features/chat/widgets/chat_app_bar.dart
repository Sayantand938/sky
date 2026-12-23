import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';

/// The chat header — Sky's avatar, name and presence, plus the
/// settings button that opens the settings page.
class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({super.key, required this.onSettings});

  /// Opens the settings page (navigation stays with the parent).
  final VoidCallback onSettings;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return AppBar(
      title: Row(
        children: [
          CircleAvatar(
            backgroundColor: scheme.primaryContainer,
            child: Text(
              'S',
              style: TextStyle(color: scheme.onPrimaryContainer),
            ),
          ),
          const SizedBox(width: AppTokens.spaceSm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sky', style: textTheme.titleMedium),
              Text(
                'Online',
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        AppIconButton(
          icon: Icons.settings,
          tooltip: 'Settings',
          filled: false,
          onPressed: onSettings,
        ),
        const SizedBox(width: AppTokens.spaceSm),
      ],
    );
  }
}
