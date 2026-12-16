import '../domain/repositories.dart';
import '../domain/settings.dart';
import 'api_failure.dart';

class SettingsService {
  SettingsService(this._settings);

  static const String themeKey = 'theme';

  final SettingsRepository _settings;

  Future<AppSettings> load() async {
    final raw = await _settings.read(themeKey);
    final theme = ThemePreference.tryParse(raw) ?? AppSettings.defaultTheme;
    return AppSettings(theme: theme);
  }

  /// Null theme means "absent from the request": the stored value stays.
  Future<AppSettings> patch({String? theme}) async {
    if (theme == null) return load();
    final parsed = ThemePreference.tryParse(theme);
    if (parsed == null) {
      throw const ApiFailure(400, 'Unknown theme.', 'theme');
    }
    await _settings.write(themeKey, parsed.name);
    return AppSettings(theme: parsed);
  }

  Future<AppSettings> setTheme(ThemePreference theme) =>
      patch(theme: theme.name);
}
