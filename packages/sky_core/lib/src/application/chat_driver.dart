import 'dart:async';

import '../domain/chat_message.dart';
import '../domain/chat_session.dart';
import '../domain/context_compactor.dart';
import 'engine.dart';

/// The canonical conversation orchestration — pure Dart, the SINGLE
/// source of truth for conversation state, shared by every frontend
/// (the Flutter GUI and the headless CLI both render and drive this
/// object; no frontend keeps its own message mirror).
///
/// [send] performs the whole dance:
///
/// 1. **Synchronously** appends the user message — a frontend can
///    call `send()` and rebuild immediately to show it (optimistic
///    UI without a local mirror)
/// 2. persists, plans compaction, folds the old prefix into the
///    running summary when it fires
/// 3. asks the engine for a reply over the verbatim tail + summary
/// 4. splits the reply into bubbles, appends them as Sky messages,
///    persists again — and returns the appended messages
///
/// The reply phase (2–4) is **serialized**: concurrent sends queue
/// instead of interleaving compaction/reply appends. An **epoch**
/// guard makes in-flight replies stale the moment [clear] or
/// [newSession] runs — a late reply can never repopulate a cleared
/// conversation. All persists flow through the same queue and read
/// the latest session at execution time, so an older save can never
/// overwrite a newer state on disk.
///
/// Commands (/new, /cls, ...) are frontend concerns and map to
/// [newSession] / [clear].
class ChatDriver {
  ChatDriver(
    this.engine, {
    ChatSession? initialSession,
    int triggerTokens = defaultCompactionTriggerTokens,
    int tailTokens = defaultCompactionTailTokens,
    DateTime Function()? now,
  }) : _session = initialSession ?? ChatSession.create(),
       _triggerTokens = triggerTokens,
       _tailTokens = tailTokens,
       _now = now ?? DateTime.now;

  final SkyEngine engine;
  final int _triggerTokens;
  final int _tailTokens;
  final DateTime Function() _now;

  ChatSession _session;

  /// Bumped by [clear] / [newSession]; in-flight reply flows capture
  /// it and abort when it changes.
  int _epoch = 0;

  /// The serialization queue tail — every persist and reply flow
  /// chains onto it.
  Future<void> _tail = Future<void>.value();

  /// The current session state (messages, compaction summary) — the
  /// one and only conversation state.
  ChatSession get session => _session;

  /// Loads the latest persisted session from the engine.
  Future<void> load() async {
    _session = await engine.loadSession();
  }

  /// Sends [text] as the user; returns the Sky messages appended for
  /// the reply (empty when the flow went stale — see the epoch
  /// guard — or the reply split into nothing).
  ///
  /// The user message is appended **synchronously** (before the
  /// first await), so callers can rebuild immediately. Throws
  /// whatever [SkyBackend.replyTo] throws (ChatFailure subtypes) —
  /// the user message is already persisted at that point.
  Future<List<ChatMessage>> send(String text) async {
    final trimmed = text.trim();
    final epoch = _epoch;
    // Phase 1 — synchronous append (optimistic UI reads [session]
    // right after this call returns).
    _session = _session.copyWith(
      messages: [
        ..._session.messages,
        ChatMessage(
          id: _nextId(),
          author: MessageAuthor.me,
          text: trimmed,
          sentAt: _now(),
        ),
      ],
      updatedAt: _now(),
    );
    // Phase 2 — serialized persist + compaction + reply.
    return _serialized(() => _replyFlow(epoch));
  }

  /// Appends a Sky message directly (the BYOK onboarding hint) —
  /// synchronously, like [send]'s phase 1 — and persists it.
  Future<void> addSkyMessage(String text) async {
    _session = _session.copyWith(
      messages: [
        ..._session.messages,
        ChatMessage(
          id: _nextId(),
          author: MessageAuthor.sky,
          text: text,
          sentAt: _now(),
        ),
      ],
      updatedAt: _now(),
    );
    await _serialized(() => engine.saveSession(_session));
  }

  /// Fetches Sky's proactive briefing and appends it as her first
  /// message. Returns the appended message, or null when the
  /// briefing was empty or the flow went stale. Throws [ChatFailure]
  /// subtypes — frontends decide whether to surface them (the GUI
  /// stays silent on launch; the CLI prints the error).
  Future<ChatMessage?> fetchBriefing() async {
    final epoch = _epoch;
    final text = await engine.briefing();
    if (epoch != _epoch) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final message = ChatMessage(
      id: _nextId(),
      author: MessageAuthor.sky,
      text: trimmed,
      sentAt: _now(),
    );
    _session = _session.copyWith(
      messages: [..._session.messages, message],
      updatedAt: _now(),
    );
    await _serialized(() => engine.saveSession(_session));
    return message;
  }

  /// Rotates to a fresh session (`/new`); the old session file stays
  /// on disk untouched. In-flight replies go stale immediately.
  Future<void> newSession() async {
    _epoch++;
    _session = ChatSession.create(now: _now());
    await _serialized(() => engine.saveSession(_session));
  }

  /// Clears the current session's messages and compaction state
  /// (`/cls`) — the session itself continues. In-flight replies go
  /// stale immediately.
  Future<void> clear() async {
    _epoch++;
    _session = _session.copyWith(
      messages: const [],
      clearCompaction: true,
      updatedAt: _now(),
    );
    await _serialized(() => engine.saveSession(_session));
  }

  /// The serialized reply flow: persist, compact, reply, append.
  Future<List<ChatMessage>> _replyFlow(int epoch) async {
    await engine.saveSession(_session);
    if (epoch != _epoch) return const [];

    final plan = planCompaction(
      _session.messages,
      compactedUpToIndex: _session.compactedUpToIndex,
      triggerTokens: _triggerTokens,
      tailTokens: _tailTokens,
    );
    if (plan != null) {
      final summary = await engine.summarizeHistory(
        plan.toSummarize,
        previousSummary: _session.compactionSummary,
      );
      if (epoch != _epoch) return const [];
      _session = _session.copyWith(
        compactionSummary: summary,
        compactedUpToIndex: plan.splitIndex,
        updatedAt: _now(),
      );
    }

    final history = _session.messages.sublist(
      _session.compactedUpToIndex,
    );
    final reply = await engine.replyTo(
      List.of(history),
      earlierSummary: _session.compactionSummary,
    );
    if (epoch != _epoch) return const [];

    final parts = splitReplyBubbles(reply);
    final messages = [..._session.messages];
    final appended = <ChatMessage>[];
    for (final part in parts) {
      final message = ChatMessage(
        id: _nextId(messages),
        author: MessageAuthor.sky,
        text: part,
        sentAt: _now(),
      );
      messages.add(message);
      appended.add(message);
    }
    _session = _session.copyWith(messages: messages, updatedAt: _now());
    await engine.saveSession(_session);
    return appended;
  }

  /// Runs [body] after every previously queued flow has finished.
  /// Persists read [_session] at execution time, so the last save
  /// always carries the freshest state.
  Future<T> _serialized<T>(Future<T> Function() body) async {
    final previous = _tail;
    final completer = Completer<void>();
    _tail = completer.future;
    await previous;
    try {
      return await body();
    } finally {
      completer.complete();
    }
  }

  int _nextId([List<ChatMessage>? messages]) {
    final list = messages ?? _session.messages;
    var max = 0;
    for (final m in list) {
      if (m.id > max) max = m.id;
    }
    return max + 1;
  }
}
