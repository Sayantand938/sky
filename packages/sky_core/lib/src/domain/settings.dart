enum ThemePreference {
  system,
  light,
  dark;

  static ThemePreference? tryParse(String? raw) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

/// Chat models the user can switch between in Settings, with the reasoning
/// effort sent to the OpenCode Go API for each.
enum ChatModel {
  deepseekFlash(
    id: 'deepseek-v4.1-flash',
    label: 'DeepSeek V4.1 Flash 1214',
    effort: 'high',
  ),
  museEmber(id: 'muse-ember-1.1', label: 'Muse Ember 1.1', effort: 'xhigh');

  const ChatModel({required this.id, required this.label, required this.effort});

  /// Wire id sent to the chat completions API.
  final String id;

  /// Display name shown in Settings.
  final String label;

  /// reasoning_effort value sent with requests using this model.
  final String effort;

  static ChatModel? tryParse(String? raw) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
    return null;
  }

  static ChatModel? fromId(String? id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return null;
  }
}

/// User-facing settings stored by the backend.
class AppSettings {
  const AppSettings({
    required this.theme,
    this.model = ChatModel.deepseekFlash,
  });

  static const ThemePreference defaultTheme = ThemePreference.system;
  static const ChatModel defaultModel = ChatModel.deepseekFlash;
  static const AppSettings defaults = AppSettings(theme: defaultTheme);

  final ThemePreference theme;
  final ChatModel model;

  AppSettings copyWith({ThemePreference? theme, ChatModel? model}) =>
      AppSettings(
        theme: theme ?? this.theme,
        model: model ?? this.model,
      );

  Map<String, Object?> toJson() => {
        'theme': theme.name,
        'model': model.name,
      };
}

/// Runtime limits/defaults for the settings shape, exposed by GET /api/contract.
class SettingsLimits {
  static const ThemePreference defaultTheme = AppSettings.defaultTheme;
  static const List<String> themeValues = ['system', 'light', 'dark'];
  static const ChatModel defaultModel = AppSettings.defaultModel;
  static const List<String> modelValues = [
    'deepseekFlash',
    'museEmber',
  ];

  static Map<String, Object?> toJson() => {
        'themeDefault': defaultTheme.name,
        'themeValues': themeValues,
        'modelDefault': defaultModel.name,
        'modelValues': modelValues,
      };
}
