import '../domain/chat_message.dart';
import '../domain/pending_action.dart';
import '../domain/reply_engine.dart';
import '../domain/repositories.dart';
import '../domain/validate_message.dart';
import 'api_failure.dart';
import 'settings_service.dart';

class ChatService {
  ChatService(
    this._messages, {
    required ReplyEngine engine,
    PendingActionRepository? actions,
    SettingsRepository? settings,
    DateTime Function()? now,
  })  : _engine = engine,
        _actions = actions,
        _settings = settings,
        _now = now ?? DateTime.now;

  final ChatRepository _messages;
  final ReplyEngine _engine;
  final PendingActionRepository? _actions;
  final SettingsRepository? _settings;
  final DateTime Function() _now;

  Future<ChatPage> list() async {
    final page = await _messages.list();
    final actions = _actions;
    if (actions == null) return page;
    final botIds = [
      for (final message in page.messages)
        if (message.role == MessageRole.bot) message.id,
    ];
    final byMessage = <String, List<PendingAction>>{};
    for (final action in await actions.listForMessages(botIds)) {
      byMessage.putIfAbsent(action.replyMessageId, () => []).add(action);
    }
    return ChatPage(
      messages: [
        for (final message in page.messages)
          message.actions.isNotEmpty
              ? message
              : message.copyWith(actions: byMessage[message.id] ?? const []),
      ],
      totalMessages: page.totalMessages,
    );
  }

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

  Future<ChatExchange?> _withActions(ChatExchange exchange) async {
    final actions = _actions;
    if (actions == null) return exchange;
    final pending = await actions.listForMessages([exchange.replyMessage.id]);
    if (pending.isEmpty) return exchange;
    return ChatExchange(
      userMessage: exchange.userMessage,
      replyMessage: exchange.replyMessage.copyWith(actions: pending),
    );
  }

  /// [id] comes from the client, so a retried send returns the saved exchange.
  Future<SentExchange> send({
    required String id,
    required String text,
    String? apiKey,
    ReplySink? sink,
  }) async {
    final idError = validateMessageId(id);
    if (idError != null) {
      throw ApiFailure(400, idError.message, idError.field);
    }
    final existing = await _messages.findExchange(id);
    if (existing != null) {
      final withActions = await _withActions(existing) ?? existing;
      return SentExchange(
        exchange: withActions,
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
    var visibleDelta = false;
    ReplySink? wrappedSink;
    if (sink != null) {
      wrappedSink = ReplySink(
        onDelta: (delta) {
          visibleDelta = true;
          sink.onDelta?.call(delta);
        },
        onReset: () {
          visibleDelta = false;
          sink.onReset?.call();
        },
        onStatus: sink.onStatus,
      );
    }
    final modelId = _settings == null
        ? null
        : (await SettingsService(_settings).load()).model.id;
    final ReplyResult result;
    try {
      result = await _engine.replyTo(
        history,
        apiKey: apiKey,
        model: modelId,
        sink: wrappedSink,
      );
    } on ReplyException catch (error) {
      throw ApiFailure(error.statusCode, error.message);
    }

    if (sink != null &&
        !visibleDelta &&
        result.text.isNotEmpty) {
      sink.onDelta?.call(result.text);
    }

    final replyId = '$id-reply';
    final replyCreatedAt = createdAt.add(const Duration(milliseconds: 1));
    final pending = [
      for (final parked in result.actions)
        parked.toPending(
          replyMessageId: replyId,
          createdAt: replyCreatedAt,
        ),
    ];
    final exchange = ChatExchange(
      userMessage: userMessage,
      replyMessage: ChatMessage(
        id: replyId,
        role: MessageRole.bot,
        text: result.text,
        createdAt: replyCreatedAt,
        actions: pending,
      ),
    );
    await _messages.insertExchange(exchange, actions: pending);
    return SentExchange(
      exchange: exchange,
      totalMessages: await _messages.count(),
    );
  }
}
