import 'dart:async';


import 'package:sky_core/sky_core.dart';

/// ChatDriver — the single source of truth for conversation state:
/// sync user-message append, serialized reply flow, epoch guard
/// against stale replies, briefing and direct sky messages.

/// Minimal in-memory SkyEngine fake for driver tests.
class FakeEngine implements SkyEngine {
  String reply = 'ok';
  Completer<String>? replyCompleter;
  var replyCalls = 0;
  ChatFailure? failure;
  String briefingText = '';
  Completer<String>? briefingCompleter;
  ChatFailure? briefingFailure;
  ChatSession? latest;
  final savedSessions = <ChatSession>[];
  var summarizeCalls = 0;
  String? lastEarlierSummary;
  List<ChatMessage> lastHistory = [];

  @override
  bool get isLive => false;

  @override
  SkySettings get settings => SkySettings.defaults;

  @override
  Future<void> saveSettings(SkySettings settings) async {}

  @override
  Future<ChatSession> loadSession() async =>
      latest ?? ChatSession.create();

  @override
  Future<void> saveSession(ChatSession session) async {
    savedSessions.add(session);
    latest = session;
  }

  @override
  Future<ChatSession> createSession() async => ChatSession.create();

  @override
  Future<String?> readReport(String fileName) async => null;

  @override
  Future<String?> openReport(String fileName) async => null;

  @override
  Future<void> seedMemory() async {}

  @override
  Future<String> exportData() async => '{}';

  @override
  Future<int> importData(String archiveJson) async => 0;

  @override
  Future<String> replyTo(
    List<ChatMessage> history, {
    String? earlierSummary,
  }) async {
    final failure = this.failure;
    if (failure != null) throw failure;
    replyCalls++;
    lastHistory = history;
    lastEarlierSummary = earlierSummary;
    // One-shot: only the first caller waits on the completer.
    final completer = replyCompleter;
    replyCompleter = null;
    if (completer != null) return completer.future;
    return reply;
  }

  @override
  Future<String> summarizeHistory(
    List<ChatMessage> messages, {
    String? previousSummary,
  }) async {
    summarizeCalls++;
    return 'fake summary';
  }

  @override
  Future<String> briefing() async {
    final failure = briefingFailure;
    if (failure != null) throw failure;
    final completer = briefingCompleter;
    if (completer != null) return completer.future;
    return briefingText;
  }
}
