import 'dart:io';

/// Central runtime configuration and operational tunables for the Sky server.
///
/// Domain rules that are part of the API contract stay in their domain classes
/// (for example MessageLimits and ReplyEngine.defaultModel); this file holds
/// startup/environment defaults and shared timeouts, caps, and budgets.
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

abstract final class AppConfig {
  // Startup and transport defaults.
  static const defaultHost = '127.0.0.1';
  static const defaultPort = 8080;
  static const defaultDbFile = 'data/sky.db';
  static const defaultRunLog = 'data/runs.log';
  static const defaultDocumentsDir = 'data/documents';
  static const defaultBaseUrl = 'https://opencode.ai/inference/go/openai/v1';
  static const connectTimeout = Duration(seconds: 15);
  static const idleTimeout = Duration(seconds: 30);
  static const requestTimeout = Duration(seconds: 120);
  static const modelMaxAttempts = 3;
  static const modelRetryBaseDelay = Duration(milliseconds: 300);
  static const modelRetryMaxDelay = Duration(seconds: 30);
  static const modelCallDeadline = Duration(minutes: 3);
  static const modelsTimeout = Duration(seconds: 30);
  static const keyExpirySkew = Duration(seconds: 30);
  static const maxBodyBytes = 1024 * 1024;

  // Agent loop and tool execution.
  static const historyWindow = 20;
  static const maxToolRounds = 6;
  static const maxToolCalls = 12;
  static const maxToolResultChars = 16000;
  static const maxTotalToolResultChars = 80000;
  static const maxMalformedRetries = 2;
  static const toolTimeout = Duration(seconds: 60);
  static const pendingActionTtl = Duration(minutes: 15);

  // Prompt context and database schema summary.
  static const schemaSummaryMaxChars = 1500;
  static const snapshotMaxChars = 3000;
  static const snapshotDocumentsShown = 30;
  static const snapshotRecentTransactions = 5;
  static const snapshotDocumentListLimit = 1000;

  // Document tool caps.
  static const documentMaxFileBytes = 2 * 1024 * 1024;
  static const documentMaxReadChars = 7000;
  static const documentMaxListed = 200;
  static const documentMaxSearchResults = 20;
  static const documentMaxSearchLimit = 50;
  static const documentPdfTimeout = Duration(seconds: 20);
  static const documentMaxPathLength = 512;

  // Read-only database analytics.
  static const databaseRowCap = 100;
  static const databaseMaxCellLength = 2000;

  // Calculator tool caps.
  static const calculatorMaxExpressionLength = 500;
  static const calculatorMaxPrecision = 12;

  // Tool list/summary defaults and clamps.
  static const listDefaultLimit = 50;
  static const listMaxLimit = 100;
  static const summarizeDefaultLimit = 20;
  static const summarizeMaxLimit = 100;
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
    final port = int.tryParse(rawPort ?? '') ?? AppConfig.defaultPort;
    String valueOr(String key, String fallback) {
      final value = env[key]?.trim();
      return value == null || value.isEmpty ? fallback : value;
    }

    return ServerConfig(
      host: valueOr(EnvKeys.host, AppConfig.defaultHost),
      port: port,
      dbFile: valueOr(EnvKeys.dbFile, AppConfig.defaultDbFile),
      runLog: valueOr(EnvKeys.runLog, AppConfig.defaultRunLog),
      documentsDir:
          valueOr(EnvKeys.documentsDir, AppConfig.defaultDocumentsDir),
      baseUrl: valueOr(EnvKeys.baseUrl, AppConfig.defaultBaseUrl),
    );
  }

  final String host;
  final int port;
  final String dbFile;
  final String runLog;
  final String documentsDir;
  final String baseUrl;

  /// Returns the configured OpenCode key from the environment, if any.
  static String? apiKeyFromEnvironment(Map<String, String> env) {
    final fromEnv =
        env[EnvKeys.apiKey]?.trim() ?? env[EnvKeys.goApiKey]?.trim();
    return fromEnv == null || fromEnv.isEmpty ? null : fromEnv;
  }
}

/// Best-effort append-only writer for per-run stats lines.
class RunLogWriter {
  RunLogWriter(this.path, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final String path;
  final DateTime Function() _now;

  void append(String line) {
    try {
      final file = File(path);
      file.parent.createSync(recursive: true);
      final timestamp = _now().toUtc().toIso8601String();
      file.writeAsStringSync(
        '$timestamp $line\n',
        mode: FileMode.append,
        flush: true,
      );
    } on Object {
      // Run logging must never take down the server.
    }
  }
}
