import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sky_server/src/application/action_service.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/pending_action.dart';
import 'package:sky_server/src/domain/receipt_formatter.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/pending_action_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

class _FakeEngine implements ReplyEngine {
  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async =>
      const ReplyResult('hello');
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
  late Handler handler;
  late DateTime now;

  setUp(() async {
    db = AppDatabase.memory();
    chat = DriftChatRepository(db);
    actions = DriftPendingActionRepository(db);
    txRepo = DriftTransactionRepository(db);
    now = DateTime(2026, 12, 15, 13, 5);
    final tools = FinanceTools(txRepo, now: () => now).tools;
    handler = createHandler(AppServices(
      chat: ChatService(chat, engine: _FakeEngine(), actions: actions),
      actions: ActionService(
        actions: actions,
        messages: chat,
        tools: tools,
        now: () => now,
        formatter: ReceiptFormatter(now: () => now),
      ),
    ));
    await txRepo.insert(FinanceTransaction(
      id: 'txn_1',
      type: TransactionType.expense,
      amountMinor: 25000,
      category: 'Food',
      occurredAt: now,
      createdAt: now,
      updatedAt: now,
    ));
  });
  tearDown(() => db.close());

  Future<void> seed({
    required String id,
    Map<String, Object?> arguments = const {'op': 'delete', 'id': 'txn_1'},
    DateTime? expiresAt,
  }) async {
    final action = PendingAction(
      id: id,
      replyMessageId: 'm1-reply',
      tool: 'finance',
      arguments: arguments,
      summary: 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
      status: PendingActionStatus.pending,
      createdAt: now,
      expiresAt: expiresAt ?? now.add(const Duration(minutes: 15)),
    );
    await chat.insertExchange(
      ChatExchange(
        userMessage: ChatMessage(
          id: 'm1',
          role: MessageRole.user,
          text: 'delete that',
          createdAt: now,
        ),
        replyMessage: ChatMessage(
          id: 'm1-reply',
          role: MessageRole.bot,
          text: 'Confirm below.',
          createdAt: now.add(const Duration(milliseconds: 1)),
        ),
      ),
      actions: [action],
    );
  }

  Future<(int, Map<String, Object?>)> send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) async {
    final response = await handler(Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        if (body != null) 'content-type': 'application/json',
        ...?headers,
      },
      body: body == null ? null : jsonEncode(body),
    ));
    final text = await response.readAsString();
    return (
      response.statusCode,
      text.isEmpty
          ? <String, Object?>{}
          : jsonDecode(text) as Map<String, Object?>,
    );
  }

  test('confirm route returns action, message and count; list shows actions',
      () async {
    await seed(id: 'action_1');
    final (status, body) = await send(
      'POST',
      '/api/actions/action_1/confirm',
      body: const <String, Object?>{},
    );
    expect(status, 200);
    expect((body['action'] as Map)['status'], 'confirmed');
    expect((body['message'] as Map)['id'], 'action-action_1');
    expect(body['totalMessages'], 3);

    final (_, list) = await send('GET', '/api/messages');
    final messages = (list['messages'] as List).cast<Map<String, Object?>>();
    final reply = messages.firstWhere((m) => m['id'] == 'm1-reply');
    expect((reply['actions'] as List).single, {
      'id': 'action_1',
      'summary': 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
      'status': 'confirmed',
      'expiresAt': now.add(const Duration(minutes: 15)).toUtc().toIso8601String(),
    });
  });

  test('cancel route works and status conflicts return shared errors',
      () async {
    await seed(id: 'action_cancel');
    final (status, body) = await send(
      'POST',
      '/api/actions/action_cancel/cancel',
      body: const <String, Object?>{},
    );
    expect(status, 200);
    expect((body['action'] as Map)['status'], 'cancelled');
    expect((body['message'] as Map)['text'], 'Cancelled.');

    final (conflict, conflictBody) = await send(
      'POST',
      '/api/actions/action_cancel/confirm',
      body: const <String, Object?>{},
    );
    expect(conflict, 409);
    expect(conflictBody['error'], isA<String>());

    await seed(
      id: 'action_exp',
      expiresAt: now.subtract(const Duration(seconds: 1)),
    );
    final (gone, goneBody) = await send(
      'POST',
      '/api/actions/action_exp/confirm',
      body: const <String, Object?>{},
    );
    expect(gone, 410);
    expect(goneBody['error'], isA<String>());

    final (missing, _) = await send(
      'POST',
      '/api/actions/nope/confirm',
      body: const <String, Object?>{},
    );
    expect(missing, 404);

    await seed(
      id: 'action_write',
      arguments: const {'op': 'record_expense', 'amountMinor': 100},
    );
    final (nonDestructive, _) = await send(
      'POST',
      '/api/actions/action_write/confirm',
      body: const <String, Object?>{},
    );
    expect(nonDestructive, 409);
  });

  test('action routes enforce origin, method and JSON content type', () async {
    await seed(id: 'action_1');
    final remote = await send(
      'POST',
      '/api/actions/action_1/confirm',
      body: const <String, Object?>{},
      headers: {'origin': 'https://evil.example'},
    );
    expect(remote.$1, 403);

    final noJson = await handler(Request(
      'POST',
      Uri.parse('http://localhost/api/actions/action_1/confirm'),
      body: '{}',
    ));
    expect(noJson.statusCode, 415);

    final wrongMethod = await send('GET', '/api/actions/action_1/confirm');
    expect(wrongMethod.$1, 404);
  });
}
