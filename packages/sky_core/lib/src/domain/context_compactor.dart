import 'chat_message.dart';

/// Context-window budgeting for long conversations — pure domain
/// logic (no flutter, no dart:io).
///
/// Both supported models have a 1M-token context window (verified
/// live via GET /v1/models), so compaction is not about hitting a
/// wall — it is about keeping each request fast, cheap, and easy
/// for the model to attend over. Two growth sources are budgeted:
///
/// - **Conversation history** — re-sent in full every turn. When
///   the not-yet-compacted history exceeds [defaultCompactionTriggerTokens],
///   the oldest messages are folded into a running summary (by the
///   model, via the backend's summarizeHistory) and only a verbatim
///   tail of [defaultCompactionTailTokens] is kept. The summary
///   lives in the session (see ChatSession.compactionSummary), so
///   it survives restarts and is wiped by /cls with everything else.
/// - **Memory files** — injected into the system prompt every turn.
///   Capped at [defaultMemoryFileCapTokens] per turn; oversized
///   files are truncated with a pointer to read_memory_file.
///
/// Tokens are estimated as characters / [charsPerToken] — a standard
/// heuristic that needs no tokenizer dependency. It is deliberately
/// conservative for English prose.
///
/// The hard ceiling ([defaultHardCeilingTokens]) is far above the
/// trigger, so compaction always fires long before the window could
/// overflow; if history somehow exceeds the ceiling anyway, the plan
/// compacts more aggressively (a smaller tail).
const int defaultCompactionTriggerTokens = 120000;
const int defaultCompactionTailTokens = 15000;
const int defaultHardCeilingTokens = 800000;
const int defaultMemoryFileCapTokens = 30000;

/// Rough characters-per-token heuristic for English text.
const int charsPerToken = 4;

/// Per-message overhead (role, structure) beyond the text itself.
const int messageOverheadTokens = 8;

/// Estimated tokens in [text].
int estimateTextTokens(String text) =>
    (text.length / charsPerToken).ceil();

/// Estimated tokens for one chat message, including overhead.
int estimateMessageTokens(ChatMessage message) =>
    estimateTextTokens(message.text) + messageOverheadTokens;

/// Estimated tokens for [messages] (oldest first). [fromIndex]
/// skips already-compacted prefix messages.
int estimateHistoryTokens(
  List<ChatMessage> messages, {
  int fromIndex = 0,
}) {
  final start = fromIndex.clamp(0, messages.length);
  var total = 0;
  for (var i = start; i < messages.length; i++) {
    total += estimateMessageTokens(messages[i]);
  }
  return total;
}

/// The result of planning one compaction: which messages fold into
/// the summary and which stay verbatim.
class CompactionPlan {
  const CompactionPlan({
    required this.splitIndex,
    required this.toSummarize,
    required this.tail,
  });

  /// Messages before this index are covered by the (new) summary.
  final int splitIndex;

  /// The not-yet-compacted messages that fold into the summary.
  final List<ChatMessage> toSummarize;

  /// The messages kept verbatim in the next request.
  final List<ChatMessage> tail;
}

/// Plans one compaction of [messages], or returns null when the
/// not-yet-compacted history (from [compactedUpToIndex]) is still
/// under [triggerTokens].
///
/// The verbatim tail always keeps the most recent message (the
/// just-sent user message) and never exceeds [tailTokens] unless a
/// single message alone is larger. When history exceeds
/// [hardCeilingTokens] the tail is halved — compaction gets more
/// aggressive rather than risking an overflow.
CompactionPlan? planCompaction(
  List<ChatMessage> messages, {
  required int compactedUpToIndex,
  int triggerTokens = defaultCompactionTriggerTokens,
  int tailTokens = defaultCompactionTailTokens,
  int hardCeilingTokens = defaultHardCeilingTokens,
}) {
  final from = compactedUpToIndex.clamp(0, messages.length);
  final tokens = estimateHistoryTokens(messages, fromIndex: from);
  if (tokens <= triggerTokens) return null;
  // Fewer than two uncompacted messages — nothing older to fold.
  if (from >= messages.length - 1) return null;

  var effectiveTail = tailTokens;
  if (tokens > hardCeilingTokens) {
    effectiveTail = (tailTokens ~/ 2).clamp(1, tailTokens);
  }

  // Walk backwards from the newest message, accumulating the tail
  // until the budget is spent. The newest message is always kept.
  var tailStart = messages.length;
  var accumulated = 0;
  while (tailStart > from + 1) {
    final cost = estimateMessageTokens(messages[tailStart - 1]);
    final isNewest = tailStart == messages.length;
    if (!isNewest && accumulated + cost > effectiveTail) break;
    accumulated += cost;
    tailStart--;
    if (accumulated >= effectiveTail) break;
  }
  // Clamp so at least one message folds into the summary and at
  // least the newest stays verbatim.
  final split = tailStart.clamp(from + 1, messages.length - 1);
  return CompactionPlan(
    splitIndex: split,
    toSummarize: messages.sublist(from, split),
    tail: messages.sublist(split),
  );
}
