import 'package:drift/drift.dart';

import '../domain/chat_message.dart';
import '../domain/pending_action.dart';
import '../domain/repositories.dart';
import 'database.dart';
import 'pending_action_repository.dart';

class DriftChatRepository implements ChatRepository {
  DriftChatRepository(this._db);
  final AppDatabase _db;

  ChatMessage _toDomain(MessageRow row) => ChatMessage(
        id: row.id,
        role: MessageRole.values.byName(row.role),
        text: row.body,
        createdAt: DateTime.parse(row.createdAt),
      );

  @override
  Future<ChatPage> list() async {
    final total = await _db.messages.count().getSingle();
    final rows = await (_db.select(_db.messages)
          ..orderBy([
            (t) => OrderingTerm.asc(t.createdAt),
            (t) => OrderingTerm.asc(t.id),
          ]))
        .get();
    return ChatPage(
      messages: rows.map(_toDomain).toList(),
      totalMessages: total,
    );
  }

  @override
  Future<int> count() => _db.messages.count().getSingle();

  @override
  Future<ChatMessage?> findMessage(String id) async {
    final row = await (_db.select(_db.messages)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<ChatExchange?> findExchange(String userId) async {
    final replyId = '$userId-reply';
    final rows = await (_db.select(_db.messages)
          ..where((t) => t.id.isIn([userId, replyId])))
        .get();
    MessageRow? user;
    MessageRow? reply;
    for (final row in rows) {
      if (row.id == userId) user = row;
      if (row.id == replyId) reply = row;
    }
    if (user == null || reply == null) return null;
    return ChatExchange(
      userMessage: _toDomain(user),
      replyMessage: _toDomain(reply),
    );
  }

  @override
  Future<void> deleteAll() async {
    await _db.transaction(() async {
      await _db.delete(_db.pendingActions).go();
      await _db.delete(_db.messages).go();
    });
  }

  @override
  Future<void> insertExchange(
    ChatExchange exchange, {
    List<PendingAction> actions = const [],
  }) =>
      _db.transaction(() async {
        await _db.into(_db.messages).insert(
              MessagesCompanion.insert(
                id: exchange.userMessage.id,
                role: exchange.userMessage.role.name,
                body: exchange.userMessage.text,
                createdAt:
                    exchange.userMessage.createdAt.toUtc().toIso8601String(),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        await _db.into(_db.messages).insert(
              MessagesCompanion.insert(
                id: exchange.replyMessage.id,
                role: exchange.replyMessage.role.name,
                body: exchange.replyMessage.text,
                createdAt:
                    exchange.replyMessage.createdAt.toUtc().toIso8601String(),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        for (final action in actions) {
          await _db.into(_db.pendingActions).insert(
                pendingActionCompanion(action),
                mode: InsertMode.insertOrIgnore,
              );
        }
      });

  @override
  Future<void> insertMessage(ChatMessage message) async {
    await _db.into(_db.messages).insert(
          MessagesCompanion.insert(
            id: message.id,
            role: message.role.name,
            body: message.text,
            createdAt: message.createdAt.toUtc().toIso8601String(),
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }
}
