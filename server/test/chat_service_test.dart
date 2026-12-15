import 'package:sky_server/src/application/api_failure.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/pending_action.dart';
import 'package:sky_server/src/domain/repositories.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:test/test.dart';

class _MemoryChatRepository implements ChatRepository {
  final List<ChatMessage> messages = [];

  @override
  Future<ChatPage> list() async => ChatPage(
        messages: [...messages]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
        totalMessages: messages.length,
      );

  @override
  Future<int> count() async => messages.length;

  @override
  Future<ChatMessage?> findMessage(String id) async =>
      messages.where((m) => m.id == id).firstOrNull;

  @override
  Future<ChatExchange?> findExchange(String userId) async {
    final user = messages.where((m) => m.id == userId).firstOrNull;
    final reply =
        messages.where((m) => m.id == '$userId-reply').firstOrNull;
    if (user == null || reply == null) return null;
    return ChatExchange(userMessage: user, replyMessage: reply);
  }

  final Map<String, List<PendingAction>> pending = {};

  @override
  Future<void> insertExchange(
    ChatExchange exchange, {
    List<PendingAction> actions = const [],
  }) async {
    if (messages.any((m) => m.id == exchange.userMessage.id)) return;
    messages.addAll([exchange.userMessage, exchange.replyMessage]);
    for (final action in actions) {
      pending.putIfAbsent(exchange.replyMessage.id, () => []).add(action);
    }
  }

  @override
  Future<void> insertMessage(ChatMessage message) async {
    if (messages.any((m) => m.id == message.id)) return;
    messages.add(message);
  }

  @override
  Future<void> deleteAll() async {
    messages.clear();
  }
}

class _FakeEngine implements ReplyEngine {
  List<ChatMessage>? lastHistory;
  String? lastApiKey;
  String? lastModel;
  ReplyException? failure;
  String reply = 'Hello from Sky';

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    lastHistory = messages;
    lastApiKey = apiKey;
    lastModel = model;
    if (failure != null) throw failure!;
    return ReplyResult(reply);
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async => const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [ModelInfo(id: 'deepseek-v4.1-flash', name: 'DeepSeek')],
      );
}

void main() {
  late _MemoryChatRepository repository;
  late _FakeEngine engine;
  late ChatService service;
  var tick = 0;

  setUp(() {
    tick = 0;
    repository = _MemoryChatRepository();
    engine = _FakeEngine();
    service = ChatService(
      repository,
      engine: engine,
      now: () => DateTime.utc(2026, 12, 15, 10, 0, tick++),
    );
  });

  test('sends history to the engine and persists both messages', () async {
    final sent = await service.send(
      id: 'm1',
      text: '  hello  ',
      apiKey: 'key-1',
    );
    expect(sent.exchange.userMessage.text, 'hello');
    expect(sent.exchange.replyMessage.text, 'Hello from Sky');
    expect(sent.exchange.replyMessage.role, MessageRole.bot);
    expect(sent.totalMessages, 2);
    expect(engine.lastApiKey, 'key-1');
    expect(engine.lastModel, isNull);
    expect(engine.lastHistory!.map((m) => m.text), ['hello']);

    final page = await service.list();
    expect(page.totalMessages, 2);
    expect(page.messages.map((m) => m.text), ['hello', 'Hello from Sky']);
  });

  test('includes earlier conversation as context', () async {
    await service.send(id: 'm1', text: 'first');
    await service.send(id: 'm2', text: 'second');
    expect(
      engine.lastHistory!.map((m) => '${m.role.name}:${m.text}'),
      ['user:first', 'bot:Hello from Sky', 'user:second'],
    );
  });

  test('clear removes every stored message', () async {
    await service.send(id: 'm1', text: 'hello');
    await service.send(id: 'm2', text: 'again');

    final cleared = await service.clear();
    expect(cleared.messages, isEmpty);
    expect(cleared.totalMessages, 0);

    final page = await service.list();
    expect(page.messages, isEmpty);
    expect(page.totalMessages, 0);
  });

  test('engine failure becomes a 502 without storing messages', () async {
    engine.failure = const ReplyException('model down');
    await expectLater(
      service.send(id: 'm1', text: 'hello'),
      throwsA(
        isA<ApiFailure>()
            .having((f) => f.statusCode, 'status', 502)
            .having((f) => f.message, 'message', 'model down'),
      ),
    );
    expect((await service.list()).messages, isEmpty);
  });

  test('a repeated send id returns the saved exchange', () async {
    final first = await service.send(id: 'm1', text: 'hello');
    final second = await service.send(id: 'm1', text: 'different');
    expect(second.exchange.userMessage.id, first.exchange.userMessage.id);
    expect(second.totalMessages, 2);
    expect((await service.list()).totalMessages, 2);
  });

  test('empty text is refused and names text', () async {
    await expectLater(
      service.send(id: 'm1', text: '   '),
      throwsA(
        isA<ApiFailure>()
            .having((f) => f.statusCode, 'status', 400)
            .having((f) => f.field, 'field', 'text'),
      ),
    );
  });

  test('empty id is refused and names id', () async {
    await expectLater(
      service.send(id: '', text: 'hello'),
      throwsA(
        isA<ApiFailure>()
            .having((f) => f.statusCode, 'status', 400)
            .having((f) => f.field, 'field', 'id'),
      ),
    );
  });

  test('overlong text is refused', () async {
    await expectLater(
      service.send(id: 'm1', text: 'x' * 2001),
      throwsA(
        isA<ApiFailure>()
            .having((f) => f.statusCode, 'status', 400)
            .having((f) => f.field, 'field', 'text'),
      ),
    );
  });
}
