// In-thread confirmation gate for destructive tools.

import '../domain/chat_message.dart';

/// Destructive tools gated behind the user's in-thread confirmation.
const Set<String> destructiveTools = {
  'delete_memory_file',
  'delete_task',
  'delete_time_entry',
  'delete_finance_entry',
  'delete_goal',
  'delete_journal_entry',
};

final RegExp _confirmationPattern = RegExp(
  r'^(yes|yeah|yep|yup|sure|ok|okay|confirm|confirmed|do it|go ahead|'
  r'go for it|proceed|please do|yes please)\b',
);
final RegExp _denialPattern = RegExp(
  r"^(no|nope|nah|cancel|stop|don'?t|do not|never mind|abort)\b",
);

/// Sky asks in chat ("Should I delete X? This cannot be undone."),
/// the user answers yes/no, and only then does the delete run. A
/// random "yes" in an unrelated message grants nothing — a grant
/// only exists when she actually asked (a blocked tool call or a
/// destructive question in her previous message).
class ConfirmationGate {
  /// The destructive tool currently waiting on the user's answer.
  String? _pendingTool;

  /// One-shot grant — set when the user confirms a pending action,
  /// consumed by the next matching destructive execution.
  bool _granted = false;

/// Reads the latest user message for a confirmation or denial of a
/// destructive action. A grant only exists when Sky actually asked
/// — either a tool call was blocked (_pendingTool set) or her
/// previous message asked a destructive question in chat. A random
/// "yes" in an unrelated message grants nothing.
void update(List<ChatMessage> history, {required bool required}) {
  if (!required || history.isEmpty) return;
  final last = history.last;
  if (last.author != MessageAuthor.me) return;
  final text = last.text.toLowerCase().trim();
  if (_denialPattern.hasMatch(text)) {
    _pendingTool = null;
    _granted = false;
    return;
  }
  if (!_confirmationPattern.hasMatch(text)) return;
  if (_pendingTool != null) {
    _granted = true;
    return;
  }
  if (history.length < 2) return;
  final prev = history[history.length - 2];
  if (prev.author != MessageAuthor.sky) return;
  final t = prev.text.toLowerCase();
  final askedDestructive =
      t.contains('?') &&
      (t.contains('delete') ||
          t.contains('remove') ||
          t.contains('forget') ||
          t.contains('undo') ||
          t.contains('confirm'));
  if (askedDestructive) _granted = true;
}

/// Confirmation gate for destructive tools. Returns null when the
/// call may execute (consuming the one-shot grant), or the
/// tool-result string that blocks it and instructs the model to ask
/// the user and wait for their answer.
String? gate(String name) {
  if (_granted &&
      (_pendingTool == null || _pendingTool == name)) {
    _granted = false;
    _pendingTool = null;
    return null; // confirmed — execute
  }
  _pendingTool = name;
  _granted = false;
  return 'BLOCKED: $name is destructive and requires the user\'s '
      'explicit confirmation. Ask the user in your reply whether to '
      'proceed — name the exact action and mention it cannot be '
      'undone — and wait for their answer. Do not retry until they '
      'confirm.';
}
}
