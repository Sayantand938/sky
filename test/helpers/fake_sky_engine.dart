import 'package:sky_core/sky_core.dart';

import 'fake_sky_backend.dart';

/// In-memory fake of the engine contract — widget tests never touch
/// real infrastructure (test/helpers/ convention, AGENTS.md rule 2).
///
/// Chat methods delegate to a wrapped [FakeSkyBackend]; settings,
/// sessions and reports live in memory and every save is recorded,
/// so tests assert persistence through the same contract the app
/// uses. [isLive] is false — the BYOK hint never appears in tests.
class FakeSkyEngine implements SkyEngine {
  FakeSkyEngine(
    this._backend, {
    this.settings = SkySettings.defaults,
  });

  final FakeSkyBackend _backend;

  /// The current AI configuration — a plain mutable field (satisfies
  /// the interface getter) so tests can read it directly.
  @override
  SkySettings settings;

  /// Settings saves, oldest first.
  final List<SkySettings> settingsSaves = [];

  /// Session saves, oldest first (includes createSession results).
  final List<ChatSession> sessionSaves = [];

  /// Sessions created via createSession (`/new`).
  final List<ChatSession> createdSessions = [];

  /// Reports available to readReport/openReport, by file name.
  final Map<String, String> reports = {};

  @override
  bool get isLive => false;

  @override
  Future<void> saveSettings(SkySettings settings) async {
    settingsSaves.add(settings);
    this.settings = settings;
  }

  @override
  Future<ChatSession> loadSession() async => ChatSession.create();

  @override
  Future<void> saveSession(ChatSession session) async {
    sessionSaves.add(session);
  }

  @override
  Future<ChatSession> createSession() async {
    final session = ChatSession.create();
    createdSessions.add(session);
    sessionSaves.add(session);
    return session;
  }

  @override
  Future<String?> readReport(String fileName) async => reports[fileName];

  @override
  Future<String?> openReport(String fileName) async =>
      reports.containsKey(fileName) ? null : 'no report named "$fileName"';

  @override
  Future<void> seedMemory() async {}

  /// Archive handed back by exportData — tests set this to control
  /// what /export produces.
  String exportArchive = '{"app":"sky","version":1,"files":{}}';

  /// Recorded importData payloads, oldest first.
  final List<String> imports = [];

  /// What importData reports as written (tests set this).
  int importResult = 0;

  @override
  Future<String> exportData() async => exportArchive;

  @override
  Future<int> importData(String archiveJson) async {
    imports.add(archiveJson);
    return importResult;
  }

  // --- SkyBackend: delegate to the wrapped fake --------------------

  @override
  Future<String> replyTo(
    List<ChatMessage> history, {
    String? earlierSummary,
  }) => _backend.replyTo(history, earlierSummary: earlierSummary);

  @override
  Future<String> summarizeHistory(
    List<ChatMessage> messages, {
    String? previousSummary,
  }) => _backend.summarizeHistory(
    messages,
    previousSummary: previousSummary,
  );

  @override
  Future<String> briefing() => _backend.briefing();
}
