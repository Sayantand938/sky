import '../domain/config.dart';
import '../domain/pending_action.dart';
import '../domain/receipt_formatter.dart';
import '../domain/repositories.dart';

class PendingActionParker implements ActionParker {
  PendingActionParker({
    required TransactionRepository transactions,
    required SessionRepository sessions,
    DateTime Function()? now,
    ReceiptFormatter? formatter,
  })  : _transactions = transactions,
        _sessions = sessions,
        _now = now ?? DateTime.now,
        _formatter = formatter ?? ReceiptFormatter(now: now);

  final TransactionRepository _transactions;
  final SessionRepository _sessions;
  final DateTime Function() _now;
  final ReceiptFormatter _formatter;

  @override
  Future<ParkedAction> park(
    String tool,
    Map<String, Object?> arguments,
  ) async {
    final now = _now().toUtc();
    final op = arguments['op'];
    String summary;
    if (tool == 'finance' && op == 'delete') {
      final id = arguments['id'];
      final tx = id is String ? await _transactions.findById(id.trim()) : null;
      summary = tx == null
          ? _formatter.parkedGeneric(tool, arguments)
          : _formatter.parkedDeleteTransaction(tx);
    } else if (tool == 'timer' && op == 'delete') {
      final id = arguments['id'];
      final session =
          id is String ? await _sessions.findById(id.trim()) : null;
      summary = session == null
          ? _formatter.parkedGeneric(tool, arguments)
          : _formatter.parkedDeleteSession(session);
    } else {
      summary = _formatter.parkedGeneric(tool, arguments);
    }
    return ParkedAction(
      id: generateActionId(now),
      tool: tool,
      arguments: Map.unmodifiable(arguments),
      summary: summary,
      expiresAt: now.add(AppConfig.pendingActionTtl),
    );
  }
}
