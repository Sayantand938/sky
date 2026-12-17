import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';

import '../../data/settings_store.dart';
import '../../data/sky_api.dart';
import '../../theme/theme_preference.dart';

/// Settings state: backend theme setting, local API key and the facade contract.
class SettingsController extends ChangeNotifier {
  SettingsController(this._api, this._store);

  final SkyApi _api;
  final SettingsStore _store;

  ThemePreference themePreference = ThemePreference.system;
  ChatModel modelPreference = ChatModel.deepseekFlash;
  String apiKey = '';
  String? modelError;
  bool loaded = false;
  bool themeLoading = true;
  String? themeError;
  bool _disposed = false;

  /// Limits/default model always come from the core facade contract.
  ChatContract get contract => _api.contract;
  String get defaultModel => contract.defaultModel;
  String get defaultModelName => contract.defaultModelName;

  Future<void> load() async {
    // Local cache is only the pre-paint value; the backend settings win.
    final cachedTheme = await _store.readTheme();
    final key = await _store.readApiKey();
    if (_disposed) return;
    themePreference = ThemePreferenceX.fromStorage(cachedTheme);
    apiKey = key ?? '';
    try {
      final settings = await _api.loadSettings();
      if (_disposed) return;
      themePreference = settings.theme;
      modelPreference = settings.model;
      modelError = null;
      await _store.writeTheme(themePreference.storageValue);
      themeError = null;
    } on ApiFailure catch (failure) {
      themeError = failure.message;
    } on Object {
      themeError = 'Could not load settings.';
    } finally {
      themeLoading = false;
    }
    loaded = true;
    if (!_disposed) notifyListeners();
  }

  Future<void> retryTheme() async {
    if (_disposed) return;
    themeLoading = true;
    themeError = null;
    notifyListeners();
    try {
      final settings = await _api.loadSettings();
      if (_disposed) return;
      themePreference = settings.theme;
      modelPreference = settings.model;
      modelError = null;
      await _store.writeTheme(themePreference.storageValue);
      themeError = null;
    } on ApiFailure catch (failure) {
      themeError = failure.message;
    } on Object {
      themeError = 'Could not load settings.';
    } finally {
      themeLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> setThemePreference(ThemePreference preference) async {
    final previous = themePreference;
    themePreference = preference;
    if (!_disposed) notifyListeners();
    try {
      final settings = await _api.patchSettings(theme: preference.name);
      if (_disposed) return;
      themePreference = settings.theme;
      themeError = null;
      await _store.writeTheme(themePreference.storageValue);
      notifyListeners();
    } on Object {
      if (_disposed) return;
      themePreference = previous;
      themeError = 'Could not save the theme.';
      await _store.writeTheme(previous.storageValue);
      notifyListeners();
    }
  }

  Future<void> setModelPreference(ChatModel preference) async {
    final previous = modelPreference;
    modelPreference = preference;
    if (!_disposed) notifyListeners();
    try {
      final settings = await _api.patchSettings(model: preference.name);
      if (_disposed) return;
      modelPreference = settings.model;
      modelError = null;
      notifyListeners();
    } on Object {
      if (_disposed) return;
      modelPreference = previous;
      modelError = 'Could not save the model.';
      notifyListeners();
    }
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
