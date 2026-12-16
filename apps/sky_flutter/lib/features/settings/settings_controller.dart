import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';

import '../../data/settings_store.dart';
import '../../data/sky_api.dart';
import '../../theme/theme_preference.dart';

/// Settings state: theme preference, API key and the facade contract.
class SettingsController extends ChangeNotifier {
  SettingsController(this._api, this._store);

  final SkyApi _api;
  final SettingsStore _store;

  ThemePreference themePreference = ThemePreference.system;
  String apiKey = '';
  bool loaded = false;
  bool _disposed = false;

  /// Limits/default model always come from the core facade contract.
  ChatContract get contract => _api.contract;
  String get defaultModel => contract.defaultModel;
  String get defaultModelName => contract.defaultModelName;

  Future<void> load() async {
    final theme = await _store.readTheme();
    final key = await _store.readApiKey();
    if (_disposed) return;
    themePreference = ThemePreferenceX.fromStorage(theme);
    apiKey = key ?? '';
    loaded = true;
    notifyListeners();
  }

  Future<void> setThemePreference(ThemePreference preference) async {
    themePreference = preference;
    if (!_disposed) notifyListeners();
    await _store.writeTheme(preference.storageValue);
  }

  Future<void> setApiKey(String value) async {
    apiKey = value;
    if (!_disposed) notifyListeners();
    await _store.writeApiKey(value);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
