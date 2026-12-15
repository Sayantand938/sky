import 'package:sky_server/src/application/api_failure.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/domain/chat_message.dart';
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
  Future<ChatExchange?> findExchange(String userId) async {
    final user = messages.where((m) => m.id == userId).firstOrNull;
    final reply =
        messages.where((m) => m.id == '$userId-reply').firstOrNull;
    if (user == null || reply == null) return null;
    return ChatExchange(userMessage: user, replyMessage: reply);
  }

  @override
  Future<void> insertExchange(ChatExchange exchange) async {
    if (messages.any((m) => m.id == exchange.userMessage.id)) return;
    messages.addAll([exchange.userMessage, exchange.replyMessage]);
  }

  @override
  Future<void> deleteAll() async {
    messages.clear();
  }
}

void main() {
  late _MemoryChatRepository repository;
  late ChatService service;
  var tick = 0;

  setUp(() {
    tick = 0;
    repository = _MemoryChatRepository();
    service = ChatService(
      repository,
      now: () => DateTime.utc(2026, 12, 15, 10, 0, tick++),
    );
  });

  test('ping gets pong and persists both messages', () async {
    final sent = await service.send(id: 'm1', text: '  ping  ');
    expect(sent.exchange.userMessage.text, 'ping');
    expect(sent.exchange.replyMessage.text, 'pong');
    expect(sent.exchange.replyMessage.role, MessageRole.bot);
    expect(sent.totalMessages, 2);

    final page = await service.list();
    expect(page.totalMessages, 2);
    expect(page.messages.map((m) => m.text), ['ping', 'pong']);
  });

  test('clear removes every stored message', () async {
    await service.send(id: 'm1', text: 'ping');
    await service.send(id: 'm2', text: 'ping');

    final cleared = await service.clear();
    expect(cleared.messages, isEmpty);
    expect(cleared.totalMessages, 0);

    final page = await service.list();
    expect(page.messages, isEmpty);
    expect(page.totalMessages, 0);
  });

  test('non-ping gets the hint', () async {
    final sent = await service.send(id: 'm1', text: 'hello');
    expect(sent.exchange.replyMessage.text, PingPongReplyEngine.hint);
  });

  test('a repeated send id returns the saved exchange', () async {
    final first = await service.send(id: 'm1', text: 'ping');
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
      service.send(id: '', text: 'ping'),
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

