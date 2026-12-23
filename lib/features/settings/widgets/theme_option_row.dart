import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';
import '../../../ui/ui.dart';

/// One theme preset option in the settings list: a color-dot preview
/// of the preset's own palette, its name, and a checkmark when
/// selected.
///
/// Feature-specific widget (AGENTS.md quick reference): composes
/// structural Material (ListTile) with tokens — no raw styled leaf
/// widgets, no magic numbers.
class ThemeOptionRow extends StatelessWidget {
  const ThemeOptionRow({
    super.key,
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    // The preview dot shows the preset's own palette, not the
    // ambient one.
    final preview = ColorScheme.fromSeed(
      seedColor: preset.seedColor,
      brightness: brightness,
    );

    return ListTile(
      onTap: onTap,
      selected: selected,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceSm,
      ),
      leading: CircleAvatar(backgroundColor: preview.primary),
      title: Text(preset.label),
      trailing: selected ? Icon(Icons.check, color: scheme.primary) : null,
    );
  }
}
