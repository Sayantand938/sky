import 'package:sky_server/src/application/action_service.dart';
import 'package:sky_server/src/application/api_failure.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/pending_action.dart';
import 'package:sky_server/src/domain/receipt_formatter.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/pending_action_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

class _FakeEngine implements ReplyEngine {
  _FakeEngine(this.actions);
  final List<ParkedAction> actions;
  int calls = 0;
  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    calls++;
    return ReplyResult('Confirm below.', actions: actions);
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async => const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [],
      );
}

void main() {
  late AppDatabase db;
  late DriftChatRepository chat;
  late DriftPendingActionRepository actions;
  late DriftTransactionRepository txRepo;
  late DateTime now;
  late ActionService service;

  Future<void> addTx(String id) => txRepo.insert(FinanceTransaction(
        id: id,
        type: TransactionType.expense,
        amountMinor: 25000,
        category: 'Food',
        occurredAt: DateTime(2026, 12, 15, 13, 5),
        createdAt: now,
        updatedAt: now,
      ));

  Future<PendingAction> addAction({
    required String id,
    Map<String, Object?> arguments = const {'op': 'delete', 'id': 'txn_1'},
    DateTime? expiresAt,
    String replyId = 'm1-reply',
  }) async {
    final action = PendingAction(
      id: id,
      replyMessageId: replyId,
      tool: 'finance',
      arguments: arguments,
      summary: 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
      status: PendingActionStatus.pending,
      createdAt: now,
      expiresAt: expiresAt ?? now.add(const Duration(minutes: 15)),
    );
    await actions.insert(action);
    await chat.insertExchange(
      ChatExchange(
        userMessage: ChatMessage(
          id: '$replyId-user',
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
    return action;
  }

  setUp(() async {
    db = AppDatabase.memory();
    chat = DriftChatRepository(db);
    actions = DriftPendingActionRepository(db);
    txRepo = DriftTransactionRepository(db);
    now = DateTime(2026, 12, 15, 13, 5);
    service = ActionService(
      actions: actions,
      messages: chat,
      tools: FinanceTools(txRepo, now: () => now).tools,
      now: () => now,
      formatter: ReceiptFormatter(now: () => now),
    );
    await addTx('txn_1');
  });
  tearDown(() => db.close());

  test('confirm executes destructive tool, stores result and bot message',
      () async {
    await addAction(id: 'action_1');
    final result = await service.confirm('action_1');
    final action = (result['action'] as Map).cast<String, Object?>();
    expect(action['status'], 'confirmed');
    final message = (result['message'] as Map).cast<String, Object?>();
    expect(message['id'], 'action-action_1');
    expect(message['role'], 'bot');
    expect(message['text'], contains('Deleted'));
    expect(message['text'], contains('₹250.00'));
    expect(message['text'], contains('Food'));
    expect(result['totalMessages'], 3);
    expect((await actions.findById('action_1'))!.status,
        PendingActionStatus.confirmed);
    expect((await txRepo.findById('txn_1'))!.isDeleted, isTrue);
    expect(await chat.findMessage('action-action_1'), isNotNull);

    final again = await service.confirm('action_1');
    expect((again['action'] as Map)['status'], 'confirmed');
    expect((again['message'] as Map)['id'], 'action-action_1');
    expect(again['totalMessages'], 3);
  });

  test('confirm rejects expired, cancelled and non-destructive actions',
      () async {
    await addAction(
      id: 'action_exp',
      expiresAt: now.subtract(const Duration(seconds: 1)),
    );
    await expectLater(
      service.confirm('action_exp'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 410)),
    );
    expect((await actions.findById('action_exp'))!.status,
        PendingActionStatus.expired);

    await addAction(id: 'action_cancel');
    await service.cancel('action_cancel');
    await expectLater(
      service.confirm('action_cancel'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 409)),
    );

    await addAction(
      id: 'action_write',
      arguments: const {'op': 'record_expense', 'amountMinor': 100},
    );
    await expectLater(
      service.confirm('action_write'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 409)),
    );

    await expectLater(
      service.confirm('missing'),
      throwsA(isA<ApiFailure>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('cancel appends a message and is idempotent; tool failure is failed',
      () async {
    await addAction(id: 'action_cancel');
    var result = await service.cancel('action_cancel');
    expect((result['action'] as Map)['status'], 'cancelled');
    expect((result['message'] as Map)['text'], 'Cancelled.');
    expect(result['totalMessages'], 3);
    final again = await service.cancel('action_cancel');
    expect((again['action'] as Map)['status'], 'cancelled');
    expect(again['totalMessages'], 3);

    await addAction(
      id: 'action_fail',
      arguments: const {'op': 'delete', 'id': 'txn_missing'},
    );
    final failed = await service.confirm('action_fail');
    expect((failed['action'] as Map)['status'], 'failed');
    expect(
      (failed['message'] as Map)['text'],
      startsWith("Couldn't delete:"),
    );
  });

  test('ChatService stores parked actions atomically and retries see status',
      () async {
    final parked = ParkedAction(
      id: 'action_park_1',
      tool: 'finance',
      arguments: const {'op': 'delete', 'id': 'txn_1'},
      summary: 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
      expiresAt: now.add(const Duration(minutes: 15)),
    );
    final engine = _FakeEngine([parked]);
    final charService = ChatService(
      chat,
      engine: engine,
      actions: actions,
      now: () => now,
    );
    final sent = await charService.send(id: 'm1', text: 'delete that');
    expect(sent.exchange.replyMessage.actions, hasLength(1));
    expect(sent.exchange.replyMessage.actions.single.status,
        PendingActionStatus.pending);
    expect((await actions.findById('action_park_1')), isNotNull);

    final retry = await charService.send(id: 'm1', text: 'delete that');
    expect(engine.calls, 1);
    expect(retry.exchange.replyMessage.actions.single.status,
        PendingActionStatus.pending);

    final confirmed = await service.confirm('action_park_1');
    expect((confirmed['action'] as Map)['status'], 'confirmed');
    final page = await charService.list();
    final reply = page.messages.firstWhere((m) => m.id == 'm1-reply');
    expect(reply.actions.single.status, PendingActionStatus.confirmed);
  });
}
