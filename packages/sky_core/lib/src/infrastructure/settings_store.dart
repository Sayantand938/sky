import 'dart:convert';
import 'dart:io';

import '../domain/sky_settings.dart';

/// Persists the app's AI configuration (API key, model) as JSON —
/// `sky_settings.json` in the working directory, next to `memory/`.
///
/// Deliberately NOT inside `memory/`: only `.md` files there are
/// injected into the model's context, and the API key must never
/// reach the prompt. The file is gitignored like lib/secrets.dart,
/// which seeds the key on first run.
///
/// The provider is fixed to Mistral, so only the key and model are
/// stored. Legacy files that carry `provider`/`customEndpoint` keys
/// load fine — the extra keys are ignored and the model falls back
/// to Nano 5 when unrecognized.
class SettingsStore {
  SettingsStore(this.file);

  /// The settings file (the Sky app uses `sky_settings.json` in the
  /// working directory).
  final File file;

  static const String fileName = 'sky_settings.json';

  /// Loads the saved settings. A missing, unreadable or corrupt file
  /// yields [fallback] — the app passes the secrets.dart-seeded
  /// defaults so first run keeps working.
  Future<SkySettings> load({
    SkySettings fallback = SkySettings.defaults,
  }) async {
    try {
      if (!await file.exists()) return fallback;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return fallback;
      return _fromJson(decoded) ?? fallback;
    } on FileSystemException {
      return fallback;
    } on FormatException {
      return fallback;
    }
  }

  /// Writes the settings as pretty-printed JSON (human-readable and
  /// editable, like the tracking files).
  Future<void> save(SkySettings settings) => file.writeAsString(
    const JsonEncoder.withIndent('  ').convert(_toJson(settings)),
  );

  static Map<String, Object?> _toJson(SkySettings s) => {
    'apiKey': s.apiKey,
    'model': s.model.id,
  };

  /// Parses the JSON. Returns null when the shape is unrecognizable
  /// (caller falls back); lenient about missing or legacy fields.
  static SkySettings? _fromJson(Map<String, dynamic> json) {
    final apiKey = json['apiKey'];
    if (apiKey is! String) return null;
    final raw = json['model'];
    final model = raw is String ? SkyModel.fromId(raw) : null;
    return SkySettings(
      apiKey: apiKey,
      model: model ?? SkyModel.nano5,
    );
  }
}
