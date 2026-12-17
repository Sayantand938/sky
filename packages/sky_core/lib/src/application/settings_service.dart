import '../domain/repositories.dart';
import '../domain/settings.dart';
import 'api_failure.dart';

class SettingsService {
  SettingsService(this._settings);

  static const String themeKey = 'theme';
  static const String modelKey = 'model';

  final SettingsRepository _settings;

  Future<AppSettings> load() async {
    final theme =
        ThemePreference.tryParse(await _settings.read(themeKey)) ??
            AppSettings.defaultTheme;
    final model =
        ChatModel.tryParse(await _settings.read(modelKey)) ??
            AppSettings.defaultModel;
    return AppSettings(theme: theme, model: model);
  }

  /// Null fields mean "absent from the request": stored values stay.
  Future<AppSettings> patch({String? theme, String? model}) async {
    if (theme != null) {
      final parsed = ThemePreference.tryParse(theme);
      if (parsed == null) {
        throw const ApiFailure(400, 'Unknown theme.', 'theme');
      }
      await _settings.write(themeKey, parsed.name);
    }
    if (model != null) {
      final parsed = ChatModel.tryParse(model);
      if (parsed == null) {
        throw const ApiFailure(400, 'Unknown model.', 'model');
      }
      await _settings.write(modelKey, parsed.name);
    }
    return load();
  }

  Future<AppSettings> setTheme(ThemePreference theme) =>
      patch(theme: theme.name);

  Future<AppSettings> setModel(ChatModel model) =>
      patch(model: model.name);
}
