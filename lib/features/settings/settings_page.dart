import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../theme/app_theme.dart';
import '../../ui/ui.dart';
import 'widgets/model_option_row.dart';
import 'widgets/theme_option_row.dart';

/// Settings screen — app-wide preferences, reached from the chat
/// header's settings button.
///
/// Sections: the AI configuration (API key + model picker — the
/// provider is fixed to Mistral and the model is one of the two
/// supported [SkyModel] values) and the theme preset picker (3 M3
/// seed themes). The AI configuration is read from and saved through
/// the [SkyEngine] contract directly — no settings mirror in the app
/// shell (the engine is the single source of truth). The theme preset
/// arrives by constructor and is mirrored in local state so the UI
/// updates instantly while the page is open.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.preset,
    required this.onPresetChanged,
    required this.engine,
  });

  final AppThemePreset preset;
  final ValueChanged<AppThemePreset> onPresetChanged;

  /// The engine contract — the AI configuration is prefilled from
  /// engine.settings and saved via engine.saveSettings.
  final SkyEngine engine;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late AppThemePreset _selected;
  late SkyModel _model;
  late final TextEditingController _apiKeyController;
  bool _showApiKey = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.preset;
    _model = widget.engine.settings.model;
    _apiKeyController = TextEditingController(
      text: widget.engine.settings.apiKey,
    );
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    super.dispose();
  }

  void _select(AppThemePreset preset) {
    setState(() => _selected = preset);
    widget.onPresetChanged(preset);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Validates and saves the edited configuration through the
  /// engine (which persists it and rebuilds its backend).
  Future<void> _save() async {
    final apiKey = _apiKeyController.text.trim();
    if (apiKey.isEmpty) {
      _toast('API key is required');
      return;
    }
    await widget.engine.saveSettings(
      widget.engine.settings.copyWith(apiKey: apiKey, model: _model),
    );
    _toast('Settings saved');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    Widget sectionTitle(String text) => Text(
      text,
      style: textTheme.titleMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        key: const Key('settingsList'),
        padding: const EdgeInsets.all(AppTokens.spaceMd),
        children: [
          sectionTitle('Model'),
          const SizedBox(height: AppTokens.spaceSm),
          for (final model in SkyModel.values)
            ModelOptionRow(
              model: model,
              selected: model == _model,
              onTap: () => setState(() => _model = model),
            ),
          const SizedBox(height: AppTokens.spaceSm),
          AppInput(
            controller: _apiKeyController,
            hintText: 'Mistral API key',
            obscureText: !_showApiKey,
            borderRadius: AppTokens.radiusMd,
            suffixIcon: AppIconButton(
              icon:
                  _showApiKey ? Icons.visibility_off : Icons.visibility,
              tooltip:
                  _showApiKey ? 'Hide API key' : 'Show API key',
              filled: false,
              onPressed:
                  () => setState(() => _showApiKey = !_showApiKey),
            ),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(label: 'Save', onPressed: _save),
          ),
          const SizedBox(height: AppTokens.spaceMd),
          const Divider(),
          const SizedBox(height: AppTokens.spaceMd),
          sectionTitle('Theme'),
          const SizedBox(height: AppTokens.spaceSm),
          for (final preset in AppThemePreset.values)
            ThemeOptionRow(
              preset: preset,
              selected: preset == _selected,
              onTap: () => _select(preset),
            ),
        ],
      ),
    );
  }
}
