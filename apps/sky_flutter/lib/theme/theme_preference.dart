/// Theme choice stored in shared_preferences (web `sky.theme` values).
enum ThemePreference { system, light, dark }

extension ThemePreferenceX on ThemePreference {
  /// Value written to storage, matching the web.
  String get storageValue => name;

  /// Web settings label.
  String get label => switch (this) {
        ThemePreference.system => 'System',
        ThemePreference.light => 'Light',
        ThemePreference.dark => 'Dark',
      };

  static ThemePreference fromStorage(String? value) {
    if (value == 'light') return ThemePreference.light;
    if (value == 'dark') return ThemePreference.dark;
    return ThemePreference.system;
  }
}
