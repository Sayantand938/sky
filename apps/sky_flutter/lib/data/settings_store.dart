import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistence for local-only settings.
abstract interface class SettingsStore {
  Future<String?> readTheme();
  Future<void> writeTheme(String preference);
  Future<String?> readApiKey();
  Future<void> writeApiKey(String apiKey);
}

/// Theme preference in shared_preferences (also the pre-paint cache); API key
/// in flutter_secure_storage. Secrets never touch shared_preferences.
class DeviceSettingsStore implements SettingsStore {
  DeviceSettingsStore({FlutterSecureStorage? secureStorage})
      : _secure = secureStorage ?? const FlutterSecureStorage();

  /// Matches the web's localStorage keys and accepted values.
  static const String themeKey = 'sky.theme';
  static const String apiKeyKey = 'sky.apiKey';

  final FlutterSecureStorage _secure;

  @override
  Future<String?> readTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(themeKey);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> writeTheme(String preference) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(themeKey, preference);
    } on Object {
      // The choice still applies for this session.
    }
  }

  @override
  Future<String?> readApiKey() async {
    try {
      return await _secure.read(key: apiKeyKey);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> writeApiKey(String apiKey) async {
    try {
      if (apiKey.isEmpty) {
        await _secure.delete(key: apiKeyKey);
      } else {
        await _secure.write(key: apiKeyKey, value: apiKey);
      }
    } on Object {
      // Storage unavailable; the value applies for this session.
    }
  }
}
