import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../../ui/ui.dart';

/// One model option in the settings list: an icon, the model's
/// name, and a checkmark when selected.
///
/// Feature-specific widget (AGENTS.md quick reference): composes
/// structural Material (ListTile) with tokens — no raw styled leaf
/// widgets, no magic numbers. Icons are BMP codepoints on purpose
/// (non-BMP MaterialIcons render wrong on Linux desktop).
class ModelOptionRow extends StatelessWidget {
  const ModelOptionRow({
    super.key,
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final SkyModel model;
  final bool selected;
  final VoidCallback onTap;

  static IconData _iconFor(SkyModel model) => switch (model) {
    SkyModel.flash5 => Icons.bolt,
    SkyModel.nano5 => Icons.grain,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListTile(
      onTap: onTap,
      selected: selected,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceSm,
      ),
      leading: Icon(_iconFor(model), color: scheme.onSurfaceVariant),
      title: Text(model.label),
      subtitle: Text(
        model.id,
        style: TextStyle(color: scheme.onSurfaceVariant),
      ),
      trailing: selected ? Icon(Icons.check, color: scheme.primary) : null,
    );
  }
}
