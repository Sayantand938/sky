import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'features/chat/chat_page.dart';
import 'features/reports/report_view_page.dart';
import 'theme/app_theme.dart';

/// Root widget. Owns UI state only — the selected theme preset and
/// the navigator key — and talks to the engine exclusively through
/// the [SkyEngine] contract, never infrastructure (AGENTS.md rule 2).
///
/// **There is no session or settings mirror here.** Conversation
/// state (messages, compaction, persistence) lives in the injected
/// [ChatDriver] — the single source of truth every frontend shares —
/// and the AI configuration lives in the engine. This shell only
/// wires them to the UI and owns the report-open platform switch.
/// That is what keeps frontends interchangeable: a headless CLI or
/// another UI drives the same driver and engine, no callback
/// choreography to reimplement.
class SkyApp extends StatefulWidget {
  const SkyApp({
    super.key,
    required this.engine,
    required this.driver,
  });

  /// The engine contract — chat, settings, sessions, reports.
  final SkyEngine engine;

  /// The conversation driver — the single source of truth for
  /// messages and persistence (built and loaded by the composition
  /// root; tests inject one over a fake engine).
  final ChatDriver driver;

  @override
  State<SkyApp> createState() => _SkyAppState();
}

class _SkyAppState extends State<SkyApp> {
  AppThemePreset _preset = AppThemePreset.sky;
  final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  /// Opens a report Sky sent in chat. The platform switch lives
  /// here in the app layer (platform UI), while the engine provides
  /// the content/access through the contract:
  /// - Android → in-app WebView viewer (ReportViewPage) fed by
  ///   engine.readReport; no browser intent roulette, no
  ///   FileProvider plumbing
  /// - Linux → engine.openReport (the default browser, xdg-open)
  /// Returns null on success, an error message for the SnackBar.
  Future<String?> _openReport(String fileName) async {
    if (Platform.isAndroid) {
      final String html;
      try {
        final content = await widget.engine.readReport(fileName);
        if (content == null) return 'no report named "$fileName"';
        html = content;
      } on ArgumentError catch (e) {
        return e.message;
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
    return widget.engine.openReport(fileName);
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
        engine: widget.engine,
        driver: widget.driver,
        onOpenReport: _openReport,
      ),
    );
  }
}
