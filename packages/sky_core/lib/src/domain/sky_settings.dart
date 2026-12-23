/// The exact API model ids — top-level consts so they work in const
/// expressions (enum arguments, default parameter values). Verified
/// against the live `GET /v1/models` endpoint.
const String _flash5Id = 'mistral-5-flash';
const String _nano5Id = 'mistral-5-nano';

/// The supported models — the app deliberately offers only these two
/// (Mistral only; Flash 5 or Nano 5).
enum SkyModel {
  flash5(_flash5Id, 'Mistral Flash 5'),
  nano5(_nano5Id, 'Mistral Nano 5');

  const SkyModel(this.id, this.label);

  /// The exact API model id sent in every request.
  final String id;

  /// Human-readable name, shown in the settings page.
  final String label;

  /// The default model id — Nano 5. A static const (not `.id`
  /// property access, which is not a const expression) so it can be
  /// used as a default parameter value.
  static const String defaultId = _nano5Id;

  /// Parses a stored model id (or enum name). Returns null for
  /// anything unsupported — callers fall back to [nano5].
  static SkyModel? fromId(String raw) {
    for (final m in values) {
      if (m.id == raw || m.name == raw) return m;
    }
    return null;
  }
}

/// The app's AI configuration — API key and model.
///
/// Immutable with [copyWith] (AGENTS.md rule 4). The provider is
/// fixed to Mistral (the endpoint is the backend's default); the
/// model is one of [SkyModel]. Edited on the settings page and
/// persisted by the infrastructure `SettingsStore`; the app seeds
/// the API key from the gitignored lib/secrets.dart on first run.
class SkySettings {
  const SkySettings({
    this.apiKey = '',
    this.model = SkyModel.nano5,
  });

  /// Default settings — no API key yet, Nano 5.
  static const SkySettings defaults = SkySettings();

  /// The provider API key. Empty means unconfigured.
  final String apiKey;

  /// The model — one of the two supported [SkyModel] values.
  final SkyModel model;

  SkySettings copyWith({String? apiKey, SkyModel? model}) =>
      SkySettings(
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
      );
}
