import 'package:material_ui/material_ui.dart';

import '../../shared/ui/sky_button.dart';
import '../../theme/app_theme.dart';

/// Asks before `/new` erases the stored conversation, which cannot be undone.
Future<bool> confirmClearChat(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final colors = context.sky;
      return Dialog(
        backgroundColor: colors.surface2,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delete this chat?',
                  style: TextStyle(
                    color: colors.ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'All messages are erased for good. Your transactions and '
                  'timers are kept.',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SkyButton(
                      variant: SkyButtonVariant.primary,
                      onPressed: () => Navigator.of(context).pop(true),
                      label: 'Delete chat',
                    ),
                    SkyButton(
                      variant: SkyButtonVariant.ghost,
                      onPressed: () => Navigator.of(context).pop(false),
                      label: 'Cancel',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return confirmed ?? false;
}
