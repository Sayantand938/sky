import 'package:sky_core/sky_core.dart' show ThemePreference;

import 'tokens.g.dart';

export 'package:sky_core/sky_core.dart' show ThemePreference;

/// Theme choice values come from the core contract; labels/icons come from
/// `design/tokens.json` via generated `appThemes`.
extension ThemePreferenceX on ThemePreference {
  String get storageValue => name;

  String get label {
    if (this == ThemePreference.system) return 'System';
    for (final theme in appThemes) {
      if (theme.id == name) return theme.label;
    }
    return name;
  }

  String get icon {
    if (this == ThemePreference.system) return 'monitor';
    for (final theme in appThemes) {
      if (theme.id == name) return theme.dark ? 'moon' : 'sun';
    }
    return 'monitor';
  }

  static ThemePreference fromStorage(String? value) =>
      ThemePreference.tryParse(value) ?? ThemePreference.system;
}
