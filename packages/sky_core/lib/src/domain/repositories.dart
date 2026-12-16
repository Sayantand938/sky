import 'chat_message.dart';
import 'pending_action.dart';
import 'session.dart';
import 'transaction.dart';

abstract interface class SettingsRepository {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

abstract interface class ChatRepository {
  Future<ChatPage> list();
  Future<int> count();
  Future<ChatMessage?> findMessage(String id);
  Future<ChatExchange?> findExchange(String userId);
  Future<void> insertExchange(
    ChatExchange exchange, {
    List<PendingAction> actions = const [],
  });
  Future<void> insertMessage(ChatMessage message);
  Future<void> deleteAll();
}

abstract interface class PendingActionRepository {
  Future<void> insert(PendingAction action);
  Future<PendingAction?> findById(String id);
  Future<List<PendingAction>> listForMessages(List<String> messageIds);
  Future<void> resolve(
    String id,
    PendingActionStatus status,
    String? resultJson,
    DateTime at,
  );
}

abstract interface class SessionRepository {
  Future<Session?> findActive();
  Future<Session?> findById(String id);
  Future<List<Session>> list(SessionQuery query);
  Future<void> insert(Session session);
  Future<void> update(Session session);
  Future<void> delete(String id);
}

abstract interface class TransactionRepository {
  Future<FinanceTransaction?> findById(String id);
  Future<List<FinanceTransaction>> list(TransactionQuery query);
  Future<void> insert(FinanceTransaction transaction);
  Future<void> update(FinanceTransaction transaction);
  Future<void> softDelete(String id, DateTime deletedAt);
  Future<void> restore(String id, DateTime updatedAt);
  Future<TransactionSummary> summary({DateTime? from, DateTime? to});
  Future<TransactionGroupSummary> summarize({
    DateTime? from,
    DateTime? to,
    TransactionType? type,
    required String groupBy,
    int limit = 20,
  });
}
