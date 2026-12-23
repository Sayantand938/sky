import '../domain/chat_session.dart';
import '../domain/sky_settings.dart';
import 'contract.dart';

/// The engine contract — the FULL surface a frontend needs, declared
/// here in the application layer.
///
/// [SkyEngine] extends [SkyBackend] (chat) with everything else a UI
/// uses: AI settings, session persistence, HTML reports and first-run
/// seeding. Frontends — the Flutter app today, a headless CLI
/// tomorrow — depend only on this interface, never on infrastructure.
/// The composition root wires a concrete engine (MistralSkyEngine);
/// tests inject a fake (test/helpers/ convention).
///
/// Rules (AGENTS.md rules 2–3):
/// - UI layers import only the sky_core.dart barrel (domain +
///   application); infrastructure stays behind this interface.
/// - Chat errors cross as [ChatFailure] subtypes; the
///   settings/session/report methods return null or readable error
///   strings, the way the stores already behave.
/// - Pure Dart only: no flutter, no dart:io in this file.
abstract interface class SkyEngine implements SkyBackend {
  /// Whether this engine talks to a real provider. Fakes and tests
  /// return false — the UI uses it for the BYOK onboarding hint
  /// (only a live engine with an empty key needs the hint).
  bool get isLive;

  /// The current AI configuration (API key, model).
  SkySettings get settings;

  /// Persists [settings] and reconfigures the chat backend so the
  /// next message uses the new key/model.
  Future<void> saveSettings(SkySettings settings);

  /// The latest persisted session, or a fresh one when none exists.
  Future<ChatSession> loadSession();

  /// Persists [session] — every message-list change lands here.
  Future<void> saveSession(ChatSession session);

  /// Creates and persists a fresh session (`/new`); the old session
  /// file stays on disk untouched.
  Future<ChatSession> createSession();

  /// Reads an HTML report Sky sent in chat. Returns the HTML, or
  /// null when no report has that name. Throws [ArgumentError] for
  /// invalid file names (path traversal etc.).
  Future<String?> readReport(String fileName);

  /// Opens a report externally (the default browser on desktop).
  /// Returns null on success, a readable error message otherwise.
  Future<String?> openReport(String fileName);

  /// First-run seeding of Sky's own memory files (her agents.md
  /// manual). Idempotent — existing files are never overwritten.
  Future<void> seedMemory();

  /// Exports all memory data (markdown + JSON trackers under
  /// `memory/`) as a versioned JSON archive string. Settings and
  /// sessions are never included.
  Future<String> exportData();

  /// Imports a memory archive produced by [exportData]. Files in the
  /// archive replace their counterparts; other files are untouched.
  /// Returns the number of files written. Throws [FormatException] /
  /// [ArgumentError] with readable messages for invalid archives —
  /// nothing is written on failure.
  Future<int> importData(String archiveJson);
}
