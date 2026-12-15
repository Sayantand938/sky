import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sky_server/src/application/action_service.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/pending_action_repository.dart';
import 'package:test/test.dart';

class _StreamEngine implements ReplyEngine {
  int calls = 0;
  bool emitDeltas = true;
  bool fail = false;
  Completer<void>? gate;

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    calls++;
    if (gate != null) await gate!.future;
    if (fail) throw const ReplyException('model down');
    if (emitDeltas) {
      sink?.onStatus?.call('thinking', 0);
      sink?.onDelta?.call('Hi');
      sink?.onDelta?.call(' there');
      return const ReplyResult('Hi there');
    }
    return const ReplyResult('Receipt text');
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async => const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [],
      );
}

List<(String, Map<String, Object?>)> _events(String body) {
  final events = <(String, Map<String, Object?>)>[];
  for (final block in body.split('\n\n')) {
    final trimmed = block.trim();
    if (trimmed.isEmpty) continue;
    String? name;
    String? data;
    for (final line in trimmed.split('\n')) {
      if (line.startsWith('event:')) name = line.substring(6).trim();
      if (line.startsWith('data:')) data = line.substring(5).trim();
    }
    if (name != null && data != null) {
      events.add((name, jsonDecode(data) as Map<String, Object?>));
    }
  }
  return events;
}

void main() {
  late AppDatabase db;
  late DriftChatRepository chat;
  late _StreamEngine engine;
  late Handler handler;

  setUp(() {
    db = AppDatabase.memory();
    chat = DriftChatRepository(db);
    engine = _StreamEngine();
    handler = createHandler(AppServices(
      chat: ChatService(
        chat,
        engine: engine,
        actions: DriftPendingActionRepository(db),
      ),
      actions: ActionService(
        actions: DriftPendingActionRepository(db),
        messages: chat,
        tools: const [],
      ),
    ));
  });
  tearDown(() => db.close());

  Future<Response> stream(String id, String text) async => await handler(Request(
        'POST',
        Uri.parse('http://localhost/api/messages/stream'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'id': id, 'text': text}),
      ));

  test('plain reply emits status, deltas and exact done body', () async {
    final response = await stream('m1', 'hello');
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], startsWith('text/event-stream'));
    final events = _events(await response.readAsString());
    expect(events.map((e) => e.$1), ['status', 'delta', 'delta', 'done']);
    expect(events[0].$2, {'phase': 'thinking', 'round': 0});
    expect(events[1].$2, {'text': 'Hi'});
    expect(events[2].$2, {'text': ' there'});
    final done = events.last.$2;
    expect(done['totalMessages'], 2);
    expect((done['userMessage'] as Map)['id'], 'm1');
    expect((done['replyMessage'] as Map)['text'], 'Hi there');
    expect(await chat.count(), 2);
  });

  test('idempotent replay emits only done and does not call model again',
      () async {
    await (await stream('m1', 'hello')).readAsString();
    final replay = await stream('m1', 'hello');
    final events = _events(await replay.readAsString());
    expect(events.map((e) => e.$1), ['done']);
    expect(events.single.$2['totalMessages'], 2);
    expect(engine.calls, 1);
  });

  test('write-only receipt is emitted as one delta then done', () async {
    engine.emitDeltas = false;
    final events = _events(await (await stream('m1', 'log it')).readAsString());
    expect(events.map((e) => e.$1), ['delta', 'done']);
    expect(events.first.$2, {'text': 'Receipt text'});
  });

  test('engine failure emits error event and stores nothing', () async {
    engine.fail = true;
    final events = _events(await (await stream('m1', 'hello')).readAsString());
    expect(events.map((e) => e.$1), ['error']);
    expect(events.single.$2['error'], 'model down');
    expect(await chat.count(), 0);
  });

  test('validation error is emitted as an error event', () async {
    final events = _events(await (await stream('', 'hello')).readAsString());
    expect(events.map((e) => e.$1), ['error']);
    expect(events.single.$2['field'], 'id');
    expect(await chat.count(), 0);
  });

  test('disconnect still stores the exchange', () async {
    engine.gate = Completer<void>();
    final response = await stream('m1', 'hello');
    final subscription = response.read().listen((_) {});
    await subscription.cancel();
    engine.gate!.complete();
    for (var i = 0; i < 100 && await chat.count() < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(await chat.count(), 2);
  });
}
