import 'package:sky_core/sky_core.dart';

/// In-memory fake of the backend contract — widget tests never touch
/// real infrastructure (test/helpers/ convention, AGENTS.md rule 2).
///
/// The responder is handed per test: immediate replies,
/// manually-controlled delays, or a thrown [ChatFailure]. Every
/// call's history is recorded in [calls].
///
/// The briefing responder defaults to an empty string, so tests that
/// don't care about the proactive briefing see no extra message.
class FakeSkyBackend implements SkyBackend {
  FakeSkyBackend(
    this._responder, {
    Future<String> Function()? briefingResponder,
    Future<String> Function(List<ChatMessage> messages)? summarizer,
  })  : _briefingResponder = briefingResponder ?? (() async => ''),
        _summarizer = summarizer ?? ((_) async => 'summary');

  final Future<String> Function(List<ChatMessage> history) _responder;
  final Future<String> Function() _briefingResponder;
  final Future<String> Function(List<ChatMessage> messages) _summarizer;

  /// Histories the UI sent, oldest call first.
  final List<List<ChatMessage>> calls = [];

  /// Summaries the UI requested, oldest call first.
  final List<List<ChatMessage>> summarizationCalls = [];

  /// The earlierSummary values passed to replyTo, oldest first.
  final List<String?> summaryPassed = [];

  @override
  Future<String> replyTo(
    List<ChatMessage> history, {
    String? earlierSummary,
  }) {
    calls.add(history);
    summaryPassed.add(earlierSummary);
    return _responder(history);
  }

  @override
  Future<String> summarizeHistory(
    List<ChatMessage> messages, {
    String? previousSummary,
  }) {
    summarizationCalls.add(messages);
    return _summarizer(messages);
  }

  @override
  Future<String> briefing() => _briefingResponder();
}
