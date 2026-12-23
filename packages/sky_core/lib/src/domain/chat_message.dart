/// A single chat message — the domain type for the chat feature.
///
/// Immutable by rule (AGENTS.md rule 4): use [ChatMessage.copyWith]
/// for updates, never setters. Pure Dart: no flutter, no dart:ui,
/// no dart:io (AGENTS.md rule 1).
library;

/// Who sent a [ChatMessage].
enum MessageAuthor {
  /// The local user.
  me,

  /// The conversation partner (Sky).
  sky,
}

/// The delimiter the model uses to split one reply into multiple text
/// bubbles (instructed via the system prompt): a line containing only
/// `|||` between parts. Each part renders as its own message, like a
/// human sending several texts in a row.
const String messageDelimiter = '|||';

/// Splits a backend reply into individual text bubbles. A reply
/// without the delimiter is a single message (unchanged behavior).
/// Whitespace around parts is trimmed and empty parts are dropped; a
/// delimiter-only reply falls back to the whole trimmed text.
List<String> splitReply(String reply) {
  final parts = reply
      .split(RegExp(r'\s*\|\|\|\s*'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty && reply.trim().isNotEmpty) return [reply.trim()];
  return parts;
}

/// The report marker Sky emits after write_report_file — a line that
/// is exactly `[[report:filename.html]]`. Shared by every frontend
/// (GUI file cards, CLI notes, the driver's bubble splitting).
final RegExp reportMarkerPattern = RegExp(
  r'^\s*\[\[report:([^\[\]]+)\]\]\s*$',
);

/// Parses a bubble that is exactly a report marker; returns the file
/// name, or null for normal text.
String? parseReportMarker(String text) =>
    reportMarkerPattern.firstMatch(text)?.group(1);

/// Splits a backend reply into render bubbles. Like [splitReply], but
/// a report marker on its own line always becomes its own bubble —
/// even when the model forgets the [messageDelimiter] before it (the
/// GUI renders marker bubbles as file cards, so they must never be
/// glued to text).
List<String> splitReplyBubbles(String reply) {
  final parts = <String>[];
  for (final part in splitReply(reply)) {
    final buffer = StringBuffer();
    for (final line in part.split('\n')) {
      if (reportMarkerPattern.hasMatch(line)) {
        if (buffer.isNotEmpty) {
          parts.add(buffer.toString().trim());
          buffer.clear();
        }
        parts.add(line.trim());
      } else {
        buffer.writeln(line);
      }
    }
    if (buffer.isNotEmpty) parts.add(buffer.toString().trim());
  }
  return parts.where((p) => p.isNotEmpty).toList();
}

/// One message in a conversation.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.author,
    required this.text,
    required this.sentAt,
  });

  /// Unique within the conversation.
  final int id;

  /// Who sent the message.
  final MessageAuthor author;

  /// The message body.
  final String text;

  /// When the message was sent.
  final DateTime sentAt;

  /// Returns a copy with the given fields replaced.
  ChatMessage copyWith({
    int? id,
    MessageAuthor? author,
    String? text,
    DateTime? sentAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      author: author ?? this.author,
      text: text ?? this.text,
      sentAt: sentAt ?? this.sentAt,
    );
  }

  /// JSON map for persistence (session files).
  Map<String, Object?> toJson() => {
    'id': id,
    'author': author.name,
    'text': text,
    'sentAt': sentAt.toIso8601String(),
  };

  /// Parses a persisted message. Returns null on a bad shape.
  static ChatMessage? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final authorName = json['author'];
    final text = json['text'];
    final sentAtRaw = json['sentAt'];
    if (id is! int || text is! String || sentAtRaw is! String) {
      return null;
    }
    MessageAuthor? author;
    for (final a in MessageAuthor.values) {
      if (a.name == authorName) {
        author = a;
        break;
      }
    }
    if (author == null) return null;
    final sentAt = DateTime.tryParse(sentAtRaw);
    if (sentAt == null) return null;
    return ChatMessage(
      id: id,
      author: author,
      text: text,
      sentAt: sentAt,
    );
  }
}
