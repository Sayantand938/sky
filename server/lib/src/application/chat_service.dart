import '../domain/chat_message.dart';
import '../domain/reply_engine.dart';
import '../domain/repositories.dart';
import '../domain/validate_message.dart';
import 'api_failure.dart';

class ChatService {
  ChatService(
    this._messages, {
    required ReplyEngine engine,
    DateTime Function()? now,
  })  : _engine = engine,
        _now = now ?? DateTime.now;

  final ChatRepository _messages;
  final ReplyEngine _engine;
  final DateTime Function() _now;

  Future<ChatPage> list() => _messages.list();

  Future<ChatPage> clear() async {
    await _messages.deleteAll();
    return const ChatPage(messages: [], totalMessages: 0);
  }

  Future<ModelCatalog> models({String? apiKey}) async {
    try {
      return await _engine.listModels(apiKey: apiKey);
    } on ReplyException catch (error) {
      throw ApiFailure(error.statusCode, error.message);
    }
  }

  /// [id] comes from the client, so a retried send returns the saved exchange.
  Future<SentExchange> send({
    required String id,
    required String text,
    String? apiKey,
  }) async {
    final idError = validateMessageId(id);
    if (idError != null) {
      throw ApiFailure(400, idError.message, idError.field);
    }
    final existing = await _messages.findExchange(id);
    if (existing != null) {
      return SentExchange(
        exchange: existing,
        totalMessages: await _messages.count(),
      );
    }

    final trimmed = text.trim();
    final textError = validateMessageText(trimmed);
    if (textError != null) {
      throw ApiFailure(400, textError.message, textError.field);
    }

    final createdAt = _now().toUtc();
    final userMessage = ChatMessage(
      id: id,
      role: MessageRole.user,
      text: trimmed,
      createdAt: createdAt,
    );
    final history = [...(await _messages.list()).messages, userMessage];
    final String replyText;
    try {
      replyText = await _engine.replyTo(
        history,
        apiKey: apiKey,
      );
    } on ReplyException catch (error) {
      throw ApiFailure(error.statusCode, error.message);
    }

    final exchange = ChatExchange(
      userMessage: userMessage,
      replyMessage: ChatMessage(
        id: '$id-reply',
        role: MessageRole.bot,
        text: replyText,
        createdAt: createdAt.add(const Duration(milliseconds: 1)),
      ),
    );
    await _messages.insertExchange(exchange);
    return SentExchange(
      exchange: exchange,
      totalMessages: await _messages.count(),
    );
  }
}
