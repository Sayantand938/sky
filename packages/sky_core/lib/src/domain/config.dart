/// Central runtime configuration and operational tunables for Sky.
///
/// Domain rules that are part of the API contract stay in their domain classes
/// (for example MessageLimits and ReplyEngine.defaultModel); this file holds
/// shared timeouts, caps, and budgets.
abstract final class AppConfig {
  /// Returns the configured OpenCode key from the environment, if any.
  static String? apiKeyFromEnvironment(Map<String, String> env) {
    String? read(String key) {
      final value = env[key]?.trim();
      return value == null || value.isEmpty ? null : value;
    }
    return read('OPENCODE_API_KEY') ?? read('OPENCODE_GO_API_KEY');
  }

  // Startup and transport defaults.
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
