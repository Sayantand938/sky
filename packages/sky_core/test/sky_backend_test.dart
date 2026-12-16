import 'dart:async';
import 'dart:convert';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

class _StreamingEngine implements ReplyEngine {
  int calls = 0;
  String? lastApiKey;
  String reply = 'Hi there';
  bool emitEvents = true;
  bool emitReset = false;
  bool fail = false;
  Object? throwError;
  Completer<void>? gate;
  List<ParkedAction> actions = const [];

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    calls++;
    lastApiKey = apiKey;
    if (gate != null) await gate!.future;
    if (throwError != null) throw throwError!;
    if (fail) throw const ReplyException('model down');
    if (emitEvents) {
      sink?.onStatus?.call('thinking', 0);
      if (emitReset) {
        sink?.onDelta?.call('partial');
        sink?.onReset?.call();
        sink?.onDelta?.call('Final');
        return const ReplyResult('Final');
      }
      sink?.onDelta?.call('Hi');
      sink?.onDelta?.call(' there');
      return ReplyResult(reply);
    }
    return ReplyResult(reply, actions: actions);
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async {
    lastApiKey = apiKey;
    return const ModelCatalog(
      defaultModel: ReplyEngine.defaultModel,
      models: [ModelInfo(id: 'deepseek-v4.1-flash', name: 'DeepSeek')],
    );
  }
}

class _DeleteTool implements OperationTool {
  @override
  String get name => 'delete_thing';

  @override
  String get description => 'Delete a thing.';

  @override
  Map<String, Object?> get parameters => const {
        'type': 'object',
        'properties': {
          'id': {'type': 'string'},
        },
      };

  @override
  ToolEffect effectOf(Map<String, Object?> arguments) =>
      ToolEffect.destructive;

  @override
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'deleted': arguments['id']});
}

void main() {
  late AppDatabase db;
  late DriftChatRepository chatRepo;
  late DriftPendingActionRepository actionRepo;
  late _StreamingEngine engine;
  late ActionService actionService;
  late SkyBackend backend;
  late DateTime now;
  var tick = 0;
  var unexpected = 0;
  var closed = 0;

  setUp(() async {
    tick = 0;
    now = DateTime.utc(2026, 12, 15, 10);
    unexpected = 0;
    closed = 0;
    db = AppDatabase.memory();
    chatRepo = DriftChatRepository(db);
    actionRepo = DriftPendingActionRepository(db);
    engine = _StreamingEngine();
    final chatService = ChatService(
      chatRepo,
      engine: engine,
      actions: actionRepo,
      now: () => now.add(Duration(seconds: tick++)),
    );
    actionService = ActionService(
      actions: actionRepo,
      messages: chatRepo,
      tools: [_DeleteTool()],
      now: () => now,
    );
    backend = SkyBackend(
      chat: chatService,
      actions: actionService,
      settings: SettingsService(DriftSettingsRepository(db)),
      onClose: () async => closed++,
      onUnexpectedError: (error, stack) => unexpected++,
    );
  });

  tearDown(() async {
    await backend.close();
    await db.close();
  });

  Future<void> seedAction({
    String id = 'action_1',
    String replyId = 'm1-reply',
    DateTime? expiresAt,
  }) async {
    await chatRepo.insertExchange(
      ChatExchange(
        userMessage: ChatMessage(
          id: 'm1',
          role: MessageRole.user,
          text: 'delete that',
          createdAt: now,
        ),
        replyMessage: ChatMessage(
          id: replyId,
          role: MessageRole.bot,
          text: 'Confirm below.',
          createdAt: now.add(const Duration(milliseconds: 1)),
        ),
      ),
    );
    await actionRepo.insert(PendingAction(
      id: id,
      replyMessageId: replyId,
      tool: 'delete_thing',
      arguments: const {'id': 'x'},
      summary: 'Delete it?',
      status: PendingActionStatus.pending,
      createdAt: now,
      expiresAt: expiresAt ?? now.add(const Duration(minutes: 15)),
    ));
  }

  test('loadChat and clearConversation use the chat service', () async {
    final empty = await backend.loadChat();
    expect(empty.messages, isEmpty);
    expect(empty.totalMessages, 0);

    await backend.sendOnce(id: 'm1', text: 'hello');
    final loaded = await backend.loadChat();
    expect(loaded.totalMessages, 2);
    expect(loaded.messages.map((m) => m.text), ['hello', 'Hi there']);

    final cleared = await backend.clearConversation();
    expect(cleared.messages, isEmpty);
    expect(cleared.totalMessages, 0);
    expect((await backend.loadChat()).totalMessages, 0);
  });

  test('sendMessage streams status, deltas and done in order and stores',
      () async {
    final events = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    expect(events, hasLength(4));
    expect(events[0], isA<SkyChatStatus>());
    final status = events[0] as SkyChatStatus;
    expect(status.phase, 'thinking');
    expect(status.round, 0);
    expect((events[1] as SkyChatDelta).text, 'Hi');
    expect((events[2] as SkyChatDelta).text, ' there');
    final done = events[3] as SkyChatDone;
    expect(done.sent.exchange.userMessage.id, 'm1');
    expect(done.sent.exchange.replyMessage.id, 'm1-reply');
    expect(done.sent.exchange.replyMessage.text, 'Hi there');
    expect(done.sent.totalMessages, 2);

    final page = await backend.loadChat();
    expect(page.totalMessages, 2);
    expect(page.messages.map((m) => m.role),
        [MessageRole.user, MessageRole.bot]);
  });

  test('sendMessage forwards reset events in order', () async {
    engine.emitReset = true;
    final events = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    expect(
      events.map((e) => e.runtimeType).toList(),
      [
        SkyChatStatus,
        SkyChatDelta,
        SkyChatReset,
        SkyChatDelta,
        SkyChatDone,
      ],
    );
    expect((events[1] as SkyChatDelta).text, 'partial');
    expect((events[3] as SkyChatDelta).text, 'Final');
    expect((events.last as SkyChatDone).sent.exchange.replyMessage.text,
        'Final');
  });

  test('idempotent replay emits only done and does not call the engine again',
      () async {
    final first = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    final firstDone = first.last as SkyChatDone;
    final replay = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    expect(replay, hasLength(1));
    expect(replay.single, isA<SkyChatDone>());
    expect((replay.single as SkyChatDone).sent.totalMessages, 2);
    expect((replay.single as SkyChatDone).sent.exchange.userMessage.id,
        firstDone.sent.exchange.userMessage.id);
    expect(engine.calls, 1);
    expect((await backend.loadChat()).totalMessages, 2);
  });

  test('validation errors surface as error events and store nothing', () async {
    final idEvents =
        await backend.sendMessage(id: '', text: 'hello').toList();
    expect(idEvents, hasLength(1));
    final idFailure = (idEvents.single as SkyChatError).failure;
    expect(idFailure.statusCode, 400);
    expect(idFailure.field, 'id');

    final textEvents =
        await backend.sendMessage(id: 'm1', text: '   ').toList();
    expect(textEvents, hasLength(1));
    final textFailure = (textEvents.single as SkyChatError).failure;
    expect(textFailure.statusCode, 400);
    expect(textFailure.field, 'text');
    expect(engine.calls, 0);
    expect((await backend.loadChat()).totalMessages, 0);
  });

  test('engine failure becomes a 502 error event and stores nothing', () async {
    engine.fail = true;
    final events = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    expect(events, hasLength(1));
    final failure = (events.single as SkyChatError).failure;
    expect(failure.statusCode, 502);
    expect(failure.message, 'model down');
    expect((await backend.loadChat()).totalMessages, 0);
  });

  test('unexpected errors become a 500 error event and notify the hook',
      () async {
    engine.throwError = StateError('boom');
    final events = await backend.sendMessage(id: 'm1', text: 'hello').toList();
    expect(events, hasLength(1));
    final failure = (events.single as SkyChatError).failure;
    expect(failure.statusCode, 500);
    expect(failure.message, 'Internal server error.');
    expect(unexpected, 1);
    expect((await backend.loadChat()).totalMessages, 0);
  });

  test('write-only result emits the final text as one delta', () async {
    engine.emitEvents = false;
    engine.reply = 'Receipt text';
    final events = await backend.sendMessage(id: 'm1', text: 'log it').toList();
    expect(events.map((e) => e.runtimeType).toList(), [
      SkyChatDelta,
      SkyChatDone,
    ]);
    expect((events.first as SkyChatDelta).text, 'Receipt text');
  });

  test('sendMessage forwards the api key', () async {
    await backend
        .sendMessage(id: 'm1', text: 'hello', apiKey: 'key-1')
        .toList();
    expect(engine.lastApiKey, 'key-1');
  });

  test('sendOnce throws ApiFailure like the HTTP POST route', () async {
    await expectLater(
      backend.sendOnce(id: 'm1', text: ' '),
      throwsA(isA<ApiFailure>()
          .having((e) => e.statusCode, 'status', 400)
          .having((e) => e.field, 'field', 'text')),
    );
    expect((await backend.loadChat()).totalMessages, 0);
  });

  test('confirmAction and cancelAction return typed responses', () async {
    await seedAction(id: 'a_confirm');
    final confirmed = await backend.confirmAction('a_confirm');
    expect(confirmed.action.id, 'a_confirm');
    expect(confirmed.action.status, PendingActionStatus.confirmed);
    expect(confirmed.message?.id, 'action-a_confirm');
    expect(confirmed.totalMessages, 3);
    expect(confirmed.toJson()['action'], confirmed.action.toJson());

    await seedAction(id: 'a_cancel', replyId: 'm2-reply');
    final cancelled = await backend.cancelAction('a_cancel');
    expect(cancelled.action.status, PendingActionStatus.cancelled);
    expect(cancelled.message?.text, 'Cancelled.');
    expect(cancelled.totalMessages, 5);

    await expectLater(
      backend.confirmAction('missing'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('action errors surface as ApiFailure', () async {
    await seedAction(
      id: 'a_expired',
      expiresAt: now.subtract(const Duration(seconds: 1)),
    );
    await expectLater(
      backend.cancelAction('a_expired'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 410)),
    );
  });

  test('models forwards apiKey and returns the catalog', () async {
    final catalog = await backend.models(apiKey: 'k1');
    expect(catalog.defaultModel, ReplyEngine.defaultModel);
    expect(catalog.models.single.id, ReplyEngine.defaultModel);
    expect(engine.lastApiKey, 'k1');
  });

  test('contract exposes domain limits and default model', () {
    final contract = backend.contract;
    expect(contract.idMaxLength, MessageLimits.idMaxLength);
    expect(contract.textMaxLength, MessageLimits.textMaxLength);
    expect(contract.defaultModel, ReplyEngine.defaultModel);
    expect(contract.defaultModelName, ReplyEngine.defaultModelName);
    expect(contract.toJson(), {
      ...MessageLimits.toJson(),
      'defaultModel': ReplyEngine.defaultModel,
      'defaultModelName': ReplyEngine.defaultModelName,
    });
  });

  test('close invokes the close hook', () async {
    await backend.close();
    expect(closed, 1);
  });
}
