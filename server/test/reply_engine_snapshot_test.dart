import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/context_snapshot.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

Future<HttpServer> _plainServer(
  List<Map<String, Object?>> requests,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final body = await utf8.decoder.bind(request).join();
    requests.add(jsonDecode(body) as Map<String, Object?>);
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': 'OK.'},
        },
      ],
    }));
    await request.response.close();
  });
  return server;
}

List<ChatMessage> _history() => [
      ChatMessage(
        id: 'u1',
        role: MessageRole.user,
        text: 'What did I spend today?',
        createdAt: DateTime.utc(2026, 12, 15),
      ),
    ];

void main() {
  test('snapshot and schema appear only in trailing/static system content',
      () async {
    final requests = <Map<String, Object?>>[];
    final server = await _plainServer(requests);
    final now = DateTime.utc(2026, 12, 15, 10);
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => now,
      schemaSummary: 'Tables: transactions(id, amount_minor). Views: none.',
      snapshot: () async => const ContextSnapshot(
        todayExpenseMinor: 123450,
        todayIncomeMinor: 0,
        weekExpenseMinor: 54321,
        weekIncomeMinor: 100,
        monthExpenseMinor: 123450,
        monthIncomeMinor: 0,
        lastMonthExpenseMinor: 111111,
        lastMonthIncomeMinor: 222222,
        recentTransactions: [],
        documents: ['notes.md'],
        documentCount: 1,
      ),
      log: (_) {},
    );
    expect((await engine.replyTo(_history(), apiKey: 'k')).text, 'OK.');
    final messages = (requests.single['messages'] as List).cast<Map>();
    final staticPrompt = messages.first['content'] as String;
    expect(
      staticPrompt,
      contains('Database schema (call describe_schema only if a query fails'),
    );
    expect(staticPrompt, contains('transactions(id, amount_minor)'));
    expect(
      staticPrompt,
      contains('Answer from the live snapshot when it already contains'),
    );
    expect(staticPrompt, isNot(contains('Live snapshot')));
    final trailing = messages.lastWhere((m) => m['role'] == 'system');
    final content = trailing['content'] as String;
    expect(
      content,
      contains('Live snapshot (current, authoritative; ids are real):'),
    );
    expect(content, contains('₹1,234.50 (123450 paise)'));
    expect(
      content,
      contains(
        '- This week: expense ₹543.21 (54321 paise) · '
        'income ₹1.00 (100 paise)',
      ),
    );
    expect(
      content,
      contains(
        '- This month: expense ₹1,234.50 (123450 paise) · '
        'income ₹0.00 (0 paise)',
      ),
    );
    expect(
      content,
      contains(
        '- Last month: expense ₹1,111.11 (111111 paise) · '
        'income ₹2,222.22 (222222 paise)',
      ),
    );
    expect(content, contains('Documents (1)'));
    expect(content, contains('notes.md'));
    await engine.close();
    await server.close(force: true);
  });

  test('snapshot failure is omitted and logged without failing the reply',
      () async {
    final requests = <Map<String, Object?>>[];
    final server = await _plainServer(requests);
    final logs = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      snapshot: () async => throw StateError('broken'),
      log: logs.add,
    );
    final result = await engine.replyTo(_history(), apiKey: 'k');
    expect(result.text, 'OK.');
    expect(logs, contains('snapshot=error'));
    final messages = (requests.single['messages'] as List).cast<Map>();
    final content = messages.last['content'] as String;
    expect(content, isNot(contains('Live snapshot')));
    expect(content, contains('Current local time: '));
    await engine.close();
    await server.close(force: true);
  });
}
