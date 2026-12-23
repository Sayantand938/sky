import 'chat_message.dart';

/// A persisted chat session — one conversation saved to disk.
///
/// Immutable by rule (AGENTS.md rule 4). Pure Dart: no flutter, no
/// dart:ui, no dart:io. Sessions live in the app's `sessions/`
/// directory (gitignored, like `memory/`): `/new` rotates to a fresh
/// session (the old file is kept on disk), while `/cls` clears the
/// current session's messages but keeps the session itself.
class ChatSession {
  const ChatSession({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.messages = const [],
    this.compactionSummary,
    this.compactedUpToIndex = 0,
  });

  /// Sortable id: `session-YYYYMMDD-HHMMSS-mmm` (local time).
  final String id;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// The conversation, oldest first. The full history is kept for
  /// display and persistence — compaction only affects what is
  /// SENT to the model (see [compactionSummary]).
  final List<ChatMessage> messages;

  /// Running summary of the compacted-away prefix of [messages] —
  /// produced by the model when the history grows past the
  /// compaction trigger. Sent ahead of the verbatim tail on every
  /// request; null until the first compaction. Wiped by /cls along
  /// with the messages.
  final String? compactionSummary;

  /// How many leading messages [compactionSummary] covers —
  /// messages before this index are represented by the summary
  /// instead of being sent verbatim.
  final int compactedUpToIndex;

  /// A fresh, empty session with a sortable timestamp id.
  factory ChatSession.create({DateTime? now}) {
    final t = now ?? DateTime.now();
    String pad(int n, int width) => n.toString().padLeft(width, '0');
    final id =
        'session-${t.year}${pad(t.month, 2)}${pad(t.day, 2)}'
        '-${pad(t.hour, 2)}${pad(t.minute, 2)}${pad(t.second, 2)}'
        '-${pad(t.millisecond, 3)}';
    return ChatSession(id: id, createdAt: t, updatedAt: t);
  }

  ChatSession copyWith({
    List<ChatMessage>? messages,
    DateTime? updatedAt,
    String? compactionSummary,
    int? compactedUpToIndex,
    bool clearCompaction = false,
  }) => ChatSession(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    messages: messages ?? this.messages,
    compactionSummary: clearCompaction
        ? null
        : compactionSummary ?? this.compactionSummary,
    compactedUpToIndex:
        clearCompaction ? 0 : compactedUpToIndex ?? this.compactedUpToIndex,
  );
}
