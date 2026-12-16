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

/// User-facing settings stored by the backend.
class AppSettings {
  const AppSettings({required this.theme});

  static const ThemePreference defaultTheme = ThemePreference.system;
  static const AppSettings defaults = AppSettings(theme: defaultTheme);

  final ThemePreference theme;

  AppSettings copyWith({ThemePreference? theme}) =>
      AppSettings(theme: theme ?? this.theme);

  Map<String, Object?> toJson() => {'theme': theme.name};
}

/// Runtime limits/defaults for the settings shape, exposed by GET /api/contract.
class SettingsLimits {
  static const ThemePreference defaultTheme = AppSettings.defaultTheme;
  static const List<String> themeValues = ['system', 'light', 'dark'];

  static Map<String, Object?> toJson() => {
        'themeDefault': defaultTheme.name,
        'themeValues': themeValues,
      };
}
