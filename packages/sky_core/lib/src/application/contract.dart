import '../domain/chat_message.dart';

/// The backend contract — every method the UI needs, declared here.
///
/// Rules (AGENTS.md rules 2–3):
/// - UI layers never import infrastructure directly; they depend on
///   this interface. Tests inject a fake (see the app's
///   test/helpers/).
/// - Errors cross this boundary as [ChatFailure] subtypes, never as
///   raw exceptions.
/// - Pure Dart only: no flutter, no dart:io in this file.
abstract interface class SkyBackend {
  /// Returns Sky's reply for the given conversation [history]
  /// (oldest first, including the just-sent user message).
  ///
  /// [earlierSummary] is the running summary of compacted-away
  /// older messages (see ChatSession.compactionSummary); when given,
  /// it is sent ahead of the verbatim history so the model keeps
  /// continuity. Null/empty sends the history as-is.
  ///
  /// Throws a [ChatFailure] subtype on error.
  Future<String> replyTo(
    List<ChatMessage> history, {
    String? earlierSummary,
  });

  /// Summarizes [messages] into a compact running summary that
  /// replaces them in the context (memory compaction). [previousSummary]
  /// is the existing running summary to fold in, when chaining
  /// compactions. Returns the summary text; throws a [ChatFailure]
  /// subtype on error.
  Future<String> summarizeHistory(
    List<ChatMessage> messages, {
    String? previousSummary,
  });

  /// Proactive briefing for a fresh session — Sky initiates the
  /// conversation herself (open tasks, running timers, the day so
  /// far) instead of waiting to be asked. Returns the briefing
  /// text; throws a [ChatFailure] subtype on error.
  Future<String> briefing();
}

/// Base type for every backend failure (AGENTS.md rule 3): typed
/// failures cross the boundary, never raw exceptions. The UI catches
/// [ChatFailure] and surfaces its message.
sealed class ChatFailure implements Exception {
  const ChatFailure(this.message);

  /// Human-readable message, shown to the user.
  final String message;

  @override
  String toString() => message;
}

/// No connectivity, timeout, or unreachable API.
final class ChatNetworkFailure extends ChatFailure {
  const ChatNetworkFailure([
    super.message = 'Network error — check your connection',
  ]);
}

/// The API key was rejected (401/403).
final class ChatAuthFailure extends ChatFailure {
  const ChatAuthFailure([
    super.message = 'API key rejected — check the settings page',
  ]);
}

/// Too many requests (429).
final class ChatRateLimitFailure extends ChatFailure {
  const ChatRateLimitFailure([
    super.message = 'Rate limited — wait a moment, then retry',
  ]);
}

/// The API returned an error status or a malformed body.
final class ChatServerFailure extends ChatFailure {
  const ChatServerFailure([super.message = 'Mistral API error']);
}
