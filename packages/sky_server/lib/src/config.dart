import 'package:sky_core/sky_core.dart' show AppConfig;

export 'package:sky_core/sky_core.dart' show AppConfig, RunLogWriter;

/// Environment variable names read by the HTTP server entry point.
abstract final class EnvKeys {
  static const host = 'HOST';
  static const port = 'PORT';
  static const dbFile = 'SKY_DB_FILE';
  static const runLog = 'SKY_RUN_LOG';
  static const documentsDir = 'SKY_DOCUMENTS_DIR';
  static const baseUrl = 'OPENCODE_GO_BASE_URL';
  static const apiKey = 'OPENCODE_API_KEY';
  static const goApiKey = 'OPENCODE_GO_API_KEY';
}

abstract final class ServerDefaults {
  static const defaultHost = '127.0.0.1';
  static const defaultPort = 8080;
  static const defaultDbFile = 'data/sky.db';
  static const defaultRunLog = 'data/runs.log';
  static const defaultDocumentsDir = 'data/documents';
  static const defaultBaseUrl = 'https://opencode.ai/inference/go/openai/v1';
  static const maxBodyBytes = 1024 * 1024;
}

class ServerConfig {
  const ServerConfig({
    required this.host,
    required this.port,
    required this.dbFile,
    required this.runLog,
    required this.documentsDir,
    required this.baseUrl,
  });

  factory ServerConfig.fromEnvironment(Map<String, String> env) {
    final rawPort = env[EnvKeys.port];
    final port = int.tryParse(rawPort ?? '') ?? ServerDefaults.defaultPort;
    String valueOr(String key, String fallback) {
      final value = env[key]?.trim();
      return value == null || value.isEmpty ? fallback : value;
    }

    return ServerConfig(
      host: valueOr(EnvKeys.host, ServerDefaults.defaultHost),
      port: port,
      dbFile: valueOr(EnvKeys.dbFile, ServerDefaults.defaultDbFile),
      runLog: valueOr(EnvKeys.runLog, ServerDefaults.defaultRunLog),
      documentsDir:
          valueOr(EnvKeys.documentsDir, ServerDefaults.defaultDocumentsDir),
      baseUrl: valueOr(EnvKeys.baseUrl, ServerDefaults.defaultBaseUrl),
    );
  }

  final String host;
  final int port;
  final String dbFile;
  final String runLog;
  final String documentsDir;
  final String baseUrl;

  /// Returns the configured OpenCode key from the environment, if any.
  static String? apiKeyFromEnvironment(Map<String, String> env) =>
      AppConfig.apiKeyFromEnvironment(env);
}
