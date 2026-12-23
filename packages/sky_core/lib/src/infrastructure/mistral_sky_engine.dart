import 'dart:io';

import 'package:http/http.dart' as http;

import '../application/engine.dart';
import '../application/sky_persona.dart';
import '../domain/chat_message.dart';
import '../domain/chat_session.dart';
import '../domain/sky_settings.dart';
import 'data_transfer.dart';
import 'finance_entry_store.dart';
import 'goal_store.dart';
import 'journal_store.dart';
import 'jq_ffi_runner.dart';
import 'jq_runner.dart';
import 'memory_store.dart';
import 'memory_templates.dart';
import 'mistral_sky_backend.dart';
import 'notebook_store.dart';
import 'report_store.dart';
import 'session_store.dart';
import 'settings_store.dart';
import 'task_store.dart';
import 'time_entry_store.dart';

/// The pure engine — every store and the Mistral backend, owned here
/// behind the [SkyEngine] contract.
///
/// A frontend (the Flutter app, a headless CLI, tests) never
/// constructs stores or the backend itself: the composition root
/// builds this engine once and the frontend talks only to the
/// contract. Settings persistence + backend reconfiguration, session
/// persistence, report access, first-run seeding and the jq
/// platform switch (FFI on Android, system binary elsewhere) all
/// live inside this class — so any frontend gets identical behavior
/// for free and the UI layer stays changeable.
class MistralSkyEngine implements SkyEngine {
  MistralSkyEngine._({
    required Directory dataDir,
    required SkySettings settings,
    required http.Client? client,
    required String systemPrompt,
    required JqRunner jq,
  }) : _dataDir = dataDir,
       _memoryDir = Directory('${dataDir.path}/memory'),
       _settingsStore = SettingsStore(
         File('${dataDir.path}/${SettingsStore.fileName}'),
       ),
       _sessionStore = SessionStore(
         Directory('${dataDir.path}/${SessionStore.dirName}'),
       ),
       _reports = ReportStore(Directory('${dataDir.path}/reports')),
       _settings = settings,
       _client = client,
       _systemPrompt = systemPrompt,
       _jq = jq {
    _backend = _buildBackend();
  }

  /// Creates the engine: loads the saved AI configuration (defaults
  /// on first run — BYOK, no embedded key) and wires every store
  /// under [dataDir]. [systemPrompt] defaults to Sky's persona;
  /// [jq] defaults to the FFI runner on Android, the system jq
  /// binary elsewhere.
  static Future<MistralSkyEngine> create({
    required Directory dataDir,
    http.Client? client,
    String systemPrompt = skyPersonaPrompt,
    JqRunner? jq,
  }) async {
    final settingsStore = SettingsStore(
      File('${dataDir.path}/${SettingsStore.fileName}'),
    );
    final settings = await settingsStore.load(
      fallback: SkySettings.defaults,
    );
    return MistralSkyEngine._(
      dataDir: dataDir,
      settings: settings,
      client: client,
      systemPrompt: systemPrompt,
      jq: jq ?? (Platform.isAndroid ? FfiJqRunner() : JqRunner()),
    );
  }

  final Directory _dataDir;
  final Directory _memoryDir;
  final SettingsStore _settingsStore;
  final SessionStore _sessionStore;
  final ReportStore _reports;
  final http.Client? _client;
  final String _systemPrompt;
  final JqRunner _jq;

  SkySettings _settings;
  late MistralSkyBackend _backend;

  MistralSkyBackend _buildBackend() => MistralSkyBackend(
    apiKey: _settings.apiKey,
    model: _settings.model.id,
    systemPrompt: _systemPrompt,
    client: _client,
    memory: MemoryStore(_memoryDir),
    tasks: TaskStore(File('${_memoryDir.path}/tasks.json')),
    journal: JournalStore(Directory('${_memoryDir.path}/journal')),
    notebook: NotebookStore(File('${_memoryDir.path}/notebook.md')),
    timeEntries: TimeEntryStore(
      File('${_memoryDir.path}/time_entries.json'),
    ),
    financeEntries: FinanceEntryStore(
      File('${_memoryDir.path}/finance_entries.json'),
    ),
    goals: GoalStore(File('${_memoryDir.path}/goals.json')),
    reports: _reports,
    jq: _jq,
  );

  @override
  bool get isLive => true;

  @override
  SkySettings get settings => _settings;

  @override
  Future<void> saveSettings(SkySettings settings) async {
    await _settingsStore.save(settings);
    _settings = settings;
    _backend = _buildBackend();
  }

  @override
  Future<ChatSession> loadSession() async =>
      await _sessionStore.loadLatest() ?? await _sessionStore.create();

  @override
  Future<void> saveSession(ChatSession session) =>
      _sessionStore.save(session);

  @override
  Future<ChatSession> createSession() => _sessionStore.create();

  @override
  Future<String?> readReport(String fileName) async {
    final file = await _reports.resolve(fileName);
    if (file == null) return null;
    return file.readAsString();
  }

  @override
  Future<String?> openReport(String fileName) => _reports.open(fileName);

  @override
  Future<void> seedMemory() => seedMemoryTemplates(dir: _memoryDir);

  @override
  Future<String> exportData() => exportSkyData(_dataDir);

  @override
  Future<int> importData(String archiveJson) =>
      importSkyData(_dataDir, archiveJson);

  // --- SkyBackend: delegate to the current backend -----------------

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
