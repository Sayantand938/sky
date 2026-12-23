import 'dart:convert';
import 'dart:io';

import '../domain/chat_message.dart';
import '../domain/chat_session.dart';

/// Persists chat sessions as JSON files — `sessions/<id>.json` in the
/// working directory (gitignored, like `memory/`). One file per
/// session: `/new` rotates to a fresh file (the old one is kept),
/// `/cls` rewrites the current file with cleared messages.
///
/// Infrastructure layer — the only code allowed to touch the
/// filesystem (AGENTS.md rule 1). The UI never imports this
/// directly; the app shell wires it through callbacks.
class SessionStore {
  SessionStore(this.dir);

  /// The sessions directory (the Sky app uses `sessions/`).
  final Directory dir;

  static const String dirName = 'sessions';

  String _pathFor(String id) =>
      '${dir.path}${Platform.pathSeparator}$id.json';

  /// Creates and persists a fresh, empty session.
  ///
  /// Session ids have millisecond precision, so two creates inside
  /// the same millisecond would collide and overwrite each other's
  /// file — the loop retries until the id is unique on disk.
  Future<ChatSession> create() async {
    await dir.create(recursive: true);
    ChatSession session;
    do {
      session = ChatSession.create();
    } while (File(_pathFor(session.id)).existsSync());
    await save(session);
    return session;
  }

  /// Writes the session, creating the directory on first use.
  Future<void> save(ChatSession session) async {
    await dir.create(recursive: true);
    await File(_pathFor(session.id)).writeAsString(
      const JsonEncoder.withIndent('  ').convert(_toJson(session)),
    );
  }

  /// The most recently updated session, or null when none exist.
  Future<ChatSession?> loadLatest() async {
    final sessions = await loadAll();
    if (sessions.isEmpty) return null;
    sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sessions.first;
  }

  /// All sessions, ordered by id (chronological). Corrupt files are
  /// skipped rather than failing the whole load.
  Future<List<ChatSession>> loadAll() async {
    if (!await dir.exists()) return [];
    final sessions = <ChatSession>[];
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is Map<String, dynamic>) {
          final session = _fromJson(decoded);
          if (session != null) sessions.add(session);
        }
      } on FormatException {
        continue;
      } on FileSystemException {
        continue;
      }
    }
    sessions.sort((a, b) => a.id.compareTo(b.id));
    return sessions;
  }

  static Map<String, Object?> _toJson(ChatSession s) => {
    'id': s.id,
    'createdAt': s.createdAt.toIso8601String(),
    'updatedAt': s.updatedAt.toIso8601String(),
    'messages': s.messages.map((m) => m.toJson()).toList(),
    if (s.compactionSummary != null)
      'compactionSummary': s.compactionSummary,
    if (s.compactedUpToIndex > 0)
      'compactedUpToIndex': s.compactedUpToIndex,
  };

  /// Lenient parse — null on an unrecognizable shape; bad messages
  /// inside are skipped individually.
  static ChatSession? _fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final createdRaw = json['createdAt'];
    final updatedRaw = json['updatedAt'];
    if (id is! String ||
        createdRaw is! String ||
        updatedRaw is! String) {
      return null;
    }
    final createdAt = DateTime.tryParse(createdRaw);
    final updatedAt = DateTime.tryParse(updatedRaw);
    if (createdAt == null || updatedAt == null) return null;
    final messages = <ChatMessage>[];
    final rawMessages = json['messages'];
    if (rawMessages is List) {
      for (final raw in rawMessages) {
        if (raw is Map<String, dynamic>) {
          final m = ChatMessage.fromJson(raw);
          if (m != null) messages.add(m);
        }
      }
    }
    return ChatSession(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt,
      messages: messages,
      compactionSummary: json['compactionSummary'] as String?,
      compactedUpToIndex: json['compactedUpToIndex'] as int? ?? 0,
    );
  }
}
