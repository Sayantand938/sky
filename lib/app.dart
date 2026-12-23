import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import 'features/chat/chat_page.dart';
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
    this.initialSettings = SkySettings.defaults,
    this.onSettingsSaved,
    this.initialSession,
    this.onSessionSaved,
  });

  /// Backend override — tests pass a [SkyBackend] fake; when null,
  /// the real API backend is constructed from the settings.
  final SkyBackend? backend;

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

  /// HTML reports Sky sends in chat — shared by the backend (the
  /// write_report_file tool) and the chat's Open button.
  late final ReportStore _reports = ReportStore(Directory('reports'));

  SkyBackend _createBackend(SkySettings settings) {
    final preset = widget.backend;
    if (preset != null) return preset;
    // Seed Sky's own files (her agents.md manual) on first run —
    // real-backend path only, never in tests with a fake backend.
    unawaited(seedMemoryTemplates());
    return MistralSkyBackend(
      apiKey: settings.apiKey,
      model: settings.model.id,
      systemPrompt: skyPersonaPrompt,
      // Permanent memory + agentic task list: markdown files,
      // resolved against the working directory — run from the
      // project root.
      memory: MemoryStore(Directory('memory')),
      tasks: TaskStore(File('memory/tasks.json')),
      journal: JournalStore(Directory('memory/journal')),
      notebook: NotebookStore(File('memory/notebook.md')),
      timeEntries: TimeEntryStore(File('memory/time_entries.json')),
      financeEntries: FinanceEntryStore(
        File('memory/finance_entries.json'),
      ),
      goals: GoalStore(File('memory/goals.json')),
      reports: _reports,
      jq: JqRunner(),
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sky',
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
        onOpenReport: _reports.open,
      ),
    );
  }
}
