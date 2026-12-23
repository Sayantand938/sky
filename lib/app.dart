import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import 'features/chat/chat_page.dart';
import 'features/reports/report_view_page.dart';
import 'memory_templates.dart';
import 'sky_persona.dart';
import 'theme/app_theme.dart';

/// Root widget. Owns app-wide state (the selected theme preset, the
/// AI configuration and the current chat session) and injects
/// app-wide services — the backend — through constructors, never
/// through globals (AGENTS.md rule 2). Production wires the Mistral
/// API backend; tests inject a fake from test/helpers/.
///
/// Sessions: main.dart loads the latest session from disk and passes
/// it as [initialSession]; every message-list change comes back
/// through [onSessionSaved] (main wires it to the SessionStore), and
/// `/new` rotates to a fresh session — the old file stays on disk.
/// [onSessionSaved] null keeps everything in memory (tests).
class SkyApp extends StatefulWidget {
  const SkyApp({
    super.key,
    this.backend,
    this.dataDir,
    this.initialSettings = SkySettings.defaults,
    this.onSettingsSaved,
    this.initialSession,
    this.onSessionSaved,
  });

  /// Backend override — tests pass a [SkyBackend] fake; when null,
  /// the real API backend is constructed from the settings.
  final SkyBackend? backend;

  /// Base directory for all Sky data (memory/, sessions/, reports/,
  /// sky_settings.json). main.dart resolves it via
  /// storage_paths.dart; tests default to the working directory.
  final Directory? dataDir;

  /// The AI configuration at startup (loaded by main.dart).
  final SkySettings initialSettings;

  /// Persistence hook for settings — main.dart wires this to the
  /// settings store. Null keeps edits in memory only (tests).
  final ValueChanged<SkySettings>? onSettingsSaved;

  /// The session to restore (loaded by main.dart). Null starts a
  /// fresh in-memory session.
  final ChatSession? initialSession;

  /// Persistence hook for sessions — main.dart wires this to the
  /// session store. Null disables persistence (tests).
  final Future<void> Function(ChatSession session)? onSessionSaved;

  @override
  State<SkyApp> createState() => _SkyAppState();
}

class _SkyAppState extends State<SkyApp> {
  AppThemePreset _preset = AppThemePreset.sky;
  late SkySettings _settings = widget.initialSettings;
  late SkyBackend _backend = _createBackend(_settings);
  late ChatSession _session =
      widget.initialSession ?? ChatSession.create();
  final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  /// HTML reports Sky sends in chat — shared by the backend (the
  /// write_report_file tool) and the chat's Open button.
  late final Directory _dataDir = widget.dataDir ?? Directory.current;
  late final ReportStore _reports =
      ReportStore(Directory('${_dataDir.path}/reports'));

  SkyBackend _createBackend(SkySettings settings) {
    final preset = widget.backend;
    if (preset != null) return preset;
    final memory = Directory('${_dataDir.path}/memory');
    // Seed Sky's own files (her agents.md manual) on first run —
    // real-backend path only, never in tests with a fake backend.
    unawaited(seedMemoryTemplates(dir: memory));
    return MistralSkyBackend(
      apiKey: settings.apiKey,
      model: settings.model.id,
      systemPrompt: skyPersonaPrompt,
      // Permanent memory + agentic task list: markdown files under
      // the resolved data directory (see storage_paths.dart).
      memory: MemoryStore(memory),
      tasks: TaskStore(File('${memory.path}/tasks.json')),
      journal: JournalStore(Directory('${memory.path}/journal')),
      notebook: NotebookStore(File('${memory.path}/notebook.md')),
      timeEntries: TimeEntryStore(File('${memory.path}/time_entries.json')),
      financeEntries: FinanceEntryStore(
        File('${memory.path}/finance_entries.json'),
      ),
      goals: GoalStore(File('${memory.path}/goals.json')),
      reports: _reports,
      // jq: bundled native library via FFI on Android (no jq binary
      // exists there and app storage is noexec); the system jq
      // binary via Process.run everywhere else.
      jq: Platform.isAndroid ? FfiJqRunner() : JqRunner(),
    );
  }

  /// Settings page save: persist, then rebuild the backend so the
  /// next message uses the new key/provider/model.
  void _saveSettings(SkySettings settings) {
    setState(() {
      _settings = settings;
      _backend = _createBackend(settings);
    });
    widget.onSettingsSaved?.call(settings);
  }

  /// ChatPage reports every message-list change — persist the
  /// session so a restart restores the conversation.
  void _onMessagesChanged(List<ChatMessage> messages) {
    final save = widget.onSessionSaved;
    if (save == null) return;
    _session = _session.copyWith(
      messages: List.of(messages),
      updatedAt: DateTime.now(),
    );
    unawaited(save(_session));
  }

  /// ChatPage reports compaction state changes (a compaction ran,
  /// or /cls//new reset it) — persisted with the session.
  void _onCompactionChanged(String? summary, int compactedUpToIndex) {
    final save = widget.onSessionSaved;
    if (save == null) return;
    _session = _session.copyWith(
      compactionSummary: summary,
      compactedUpToIndex: compactedUpToIndex,
      clearCompaction: summary == null,
      updatedAt: DateTime.now(),
    );
    unawaited(save(_session));
  }

  /// `/new` — rotate to a fresh session. The old session file stays
  /// on disk untouched; the next saves land in the new file.
  void _onNewSession() {
    final save = widget.onSessionSaved;
    if (save == null) return;
    _session = ChatSession.create();
    unawaited(save(_session));
  }

  /// Opens a report Sky sent in chat. Platform switch lives here in
  /// the app layer so sky_core stays pure Dart:
  /// - Android → in-app WebView viewer (ReportViewPage); no browser
  ///   intent roulette, no FileProvider plumbing
  /// - Linux → the default browser via ReportStore.open (xdg-open)
  /// - anything else → ReportStore.open's readable error
  /// Returns null on success, an error message for the SnackBar.
  Future<String?> _openReport(String fileName) async {
    if (Platform.isAndroid) {
      final File? file;
      try {
        file = await _reports.resolve(fileName);
      } on ArgumentError catch (e) {
        return e.message;
      }
      if (file == null) return 'no report named "$fileName"';
      final String html;
      try {
        html = await file.readAsString();
      } catch (e) {
        return 'could not read the report: $e';
      }
      _navigatorKey.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => ReportViewPage(
            title: fileName,
            html: html,
          ),
        ),
      );
      return null;
    }
    return _reports.open(fileName);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sky',
      navigatorKey: _navigatorKey,
      theme: buildAppTheme(Brightness.light, preset: _preset),
      darkTheme: buildAppTheme(Brightness.dark, preset: _preset),
      home: ChatPage(
        preset: _preset,
        onPresetChanged: (preset) => setState(() => _preset = preset),
        backend: _backend,
        settings: _settings,
        onSettingsSaved: _saveSettings,
        initialMessages: _session.messages,
        onMessagesChanged: _onMessagesChanged,
        onNewSession: _onNewSession,
        initialCompactionSummary: _session.compactionSummary,
        initialCompactedUpToIndex: _session.compactedUpToIndex,
        onCompactionChanged: _onCompactionChanged,
        onOpenReport: _openReport,
        // BYOK onboarding: real backend + no key yet → Sky's first
        // message explains where the key goes, instead of a briefing
        // that could never be fetched. Fake backends (tests) and
        // keyed sessions never see this.
        byokHint: widget.backend == null && _settings.apiKey.trim().isEmpty
            ? 'hey — i run on your own mistral api key (byok, bring '
                'your own key). nothing is embedded in this app. tap '
                'the gear icon up top, paste your key, hit save — '
                'then we can talk. it stays on this device.'
            : null,
      ),
    );
  }
}
