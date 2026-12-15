import 'chat_message.dart';

abstract interface class ChatRepository {
  Future<ChatPage> list();
  Future<int> count();
  Future<ChatExchange?> findExchange(String userId);
  Future<void> insertExchange(ChatExchange exchange);
  Future<void> deleteAll();
}
