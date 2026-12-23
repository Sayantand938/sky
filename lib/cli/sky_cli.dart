import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:sky_core/sky_core.dart';

/// The headless Sky CLI — a thin input/output loop over the
/// [SkyEngine] contract and the canonical [ChatDriver] send-flow.
///
/// Pure frontend: imports only the pure `sky_core.dart` barrel,
/// never infrastructure. All I/O goes through the injected
/// [printOut]/[printErr] sinks and the [runRepl] line stream, so
/// tests drive it fully in-memory. The composition root is
/// `bin/sky.dart`.
///
/// Exit codes: 0 success · 1 chat failure · 64 usage/BYOK error.
class SkyCli {
  SkyCli(
    this.engine,
    this.driver, {
    required this.printOut,
    required this.printErr,
  });

  final SkyEngine engine;
  final ChatDriver driver;
  final void Function(String line) printOut;
  final void Function(String line) printErr;

  static const int exitOk = 0;
  static const int exitChatFailure = 1;
  static const int exitUsage = 64;

  /// The BYOK guard — a live engine with no API key cannot chat.
  /// Returns the usage exit code after printing the hint, or null
  /// when chatting is possible.
  int? _byokGuard() {
    if (engine.isLive && engine.settings.apiKey.trim().isEmpty) {
      printErr(
        'No API key configured (BYOK). Set one in the app\'s settings '
        'page, or write {"apiKey": "...", "model": "..."} to '
        'sky_settings.json in the data directory.',
      );
      return exitUsage;
    }
    return null;
  }

  /// One-shot mode: `sky "message"` — sends one message, prints the
  /// reply parts, exits.
  Future<int> runOneShot(String message) async {
    final guard = _byokGuard();
    if (guard != null) return guard;
    try {
      final appended = await driver.send(message);
      for (final m in appended) {
        _printPart(m.text);
      }
      return exitOk;
    } on ChatFailure catch (e) {
      printErr(e.message);
      return exitChatFailure;
    }
  }

  /// REPL mode: reads lines until /exit, /quit or end of stream.
  Future<int> runRepl(Stream<String> lines) async {
    final guard = _byokGuard();
    if (guard != null) return guard;

    if (driver.session.messages.isEmpty) {
      try {
        final message = await driver.fetchBriefing();
        if (message != null) printOut(message.text);
      } on ChatFailure catch (e) {
        printErr(e.message);
      }
    }
    printOut('Sky CLI — /help lists commands, /exit quits.');

    final iterator = StreamIterator(lines);
    try {
      while (await iterator.moveNext()) {
        final line = iterator.current.trim();
        if (line.isEmpty) continue;
        final code = await _handleLine(line, iterator);
        if (code != null) return code;
      }
      return exitOk;
    } finally {
      // Release the input subscription — an open stdin stream would
      // keep the VM alive after the REPL ends.
      await iterator.cancel();
    }
  }

  /// Handles one input line. Returns an exit code when the REPL
  /// should stop, null to continue.
  Future<int?> _handleLine(
    String line,
    StreamIterator<String> iterator,
  ) async {
    if (!line.startsWith('/')) {
      await _send(line);
      return null;
    }
    final parts = line.split(RegExp(r'\s+'));
    final command = parts[0];
    final rest = parts.skip(1).join(' ');
    switch (command) {
      case '/exit':
      case '/quit':
        return exitOk;
      case '/help':
        _printHelp();
      case '/new':
        await driver.newSession();
        printOut('New session started.');
      case '/cls':
      case '/clear':
        await driver.clear();
        printOut('Conversation cleared.');
      case '/export':
        await _export(rest);
      case '/import':
        return await _import(rest, iterator);
      default:
        printErr('Unknown command "$command" — /help lists commands.');
    }
    return null;
  }

  Future<void> _send(String text) async {
    try {
      final appended = await driver.send(text);
      for (final m in appended) {
        _printPart(m.text);
      }
    } on ChatFailure catch (e) {
      printErr(e.message);
    }
  }

  void _printPart(String part) {
    final reportName = parseReportMarker(part);
    if (reportName != null) {
      printOut('Report saved: $reportName (in the reports/ folder)');
      return;
    }
    printOut(part);
  }

  Future<void> _export(String pathArg) async {
    final path = pathArg.isEmpty ? 'sky-export.json' : pathArg;
    try {
      final archive = await engine.exportData();
      final files = (jsonDecode(archive) as Map)['files'] as Map;
      await File(path).writeAsString(archive);
      printOut('Exported ${files.length} files to $path');
    } on FileSystemException catch (e) {
      printErr('Export failed: ${e.message}');
    }
  }

  /// /import asks for a typed confirmation before replacing files —
  /// the answer is the NEXT input line.
  Future<int?> _import(
    String pathArg,
    StreamIterator<String> iterator,
  ) async {
    if (pathArg.isEmpty) {
      printErr('Usage: /import <path-to-archive.json>');
      return null;
    }
    final String archive;
    try {
      archive = await File(pathArg).readAsString();
    } on FileSystemException catch (e) {
      printErr('Import failed: ${e.message}');
      return null;
    }
    int fileCount;
    try {
      fileCount =
          ((jsonDecode(archive) as Map)['files'] as Map?)?.length ?? 0;
    } on FormatException {
      printErr('Import failed: not a valid archive (bad JSON).');
      return null;
    }
    printOut(
      'Import replaces $fileCount files under memory/. '
      'Type "yes" to continue:',
    );
    if (!await iterator.moveNext()) {
      printOut('Cancelled.');
      return null;
    }
    if (iterator.current.trim().toLowerCase() != 'yes') {
      printOut('Cancelled.');
      return null;
    }
    try {
      final written = await engine.importData(archive);
      printOut('Imported $written files.');
    } on FormatException catch (e) {
      printErr('Import failed: ${e.message}');
    } on ArgumentError catch (e) {
      printErr('Import failed: ${e.message}');
    }
    return null;
  }

  void _printHelp() {
    printOut('''Commands:
  /new              start a fresh session (old one stays on disk)
  /cls, /clear      clear this conversation's messages
  /export [path]    export memory data (default: sky-export.json)
  /import <path>    import a memory archive (asks to confirm)
  /help             show this help
  /exit, /quit      leave the CLI
Anything else is sent to Sky as a message.''');
  }
}
