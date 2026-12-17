import 'dart:convert';
import 'dart:io';

import 'package:sky_core/src/domain/assistant_tool.dart';
import 'package:sky_core/src/domain/chat_message.dart';
import 'package:sky_core/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

class _FakeFinanceTool implements AssistantTool {
  @override
  String get name => 'get_balance';

  @override
  String get description => 'Return the current balance';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': <String, Object?>{},
      };

  @override
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'balanceMinor': 0});
}

void main() {
  test('system prompt includes finance guidance alongside existing guidance',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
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

    final fixedNow = DateTime(2026, 12, 15, 10, 5);
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => fixedNow,
      tools: [_FakeFinanceTool()],
    );
    final reply = await engine.replyTo(
      [
        ChatMessage(
          id: 'u1',
          role: MessageRole.user,
          text: 'How much did I spend today?',
          createdAt: DateTime.utc(2026, 12, 15),
        ),
      ],
      apiKey: 'test',
    );
    expect(reply.text, 'OK.');
    expect(requests, hasLength(1));

    final messages =
        (requests.first['messages'] as List).cast<Map<String, Object?>>();
    final systemMessage = messages.first;
    expect(systemMessage['role'], 'system');
    final prompt = systemMessage['content'] as String;
    final trailing = messages
        .where((message) => message['role'] == 'system')
        .last['content'] as String;

    // Finance basics and typed write tools.
    expect(prompt, contains('INR'));
    expect(prompt, contains('paise'));
    expect(prompt, contains('amountMinor'));
    expect(prompt, contains('never pass decimals'));
    expect(prompt, contains('record_expense'));
    expect(prompt, contains('record_income'));
    expect(prompt, contains('balance'));
    expect(prompt, contains('summarize'));
    expect(prompt, contains('finance tool'));

    // Analysis guidance.
    expect(prompt, contains('query_data'));
    expect(prompt, contains('describe_schema'));
    expect(
      prompt,
      anyOf(contains('active_transactions'), contains('deleted_at IS NULL')),
    );
    expect(prompt, contains('simple lookups'));
    expect(prompt, contains('instead of several list or summarize calls'));
    expect(prompt, contains('integer seconds'));
    expect(prompt, contains('ROUND'));
    expect(prompt, contains('julianday'));
    expect(prompt, contains('Example read-only SQL queries'));
    expect(
      prompt,
      contains("date(occurred_at, 'weekday 0', '-6 days')"),
    );
    expect(
      prompt,
      contains("date(started_at, 'weekday 0', '-6 days')"),
    );
    expect(prompt, contains('Copy table values into prose exactly'));
    expect(prompt, contains('copy the cells'));
    expect(prompt, contains('PARTITION BY month'));
    expect(prompt, contains('never compare across a month boundary'));
    expect(prompt, isNot(contains('%Y-%W')));
    expect(prompt, contains("strftime('%Y-%m', occurred_at)"));
    expect(prompt, contains("COALESCE(category, 'uncategorized')"));
    expect(prompt, contains("WHERE type = 'expense'"));

    // Safety and optional fields.
    expect(prompt, contains('Never invent transaction'));
    expect(prompt, contains('Deletes are never executed directly'));
    expect(prompt, contains('press Confirm'));
    expect(prompt, contains('optional'));

    // Existing clock and document/session guidance remains.
    expect(trailing, contains('Current local time: '));
    String two(int value) => value.toString().padLeft(2, '0');
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    String date(DateTime value) =>
        '${value.year.toString().padLeft(4, '0')}-${two(value.month)}-${two(value.day)}';
    final local = fixedNow.toLocal();
    final utc = fixedNow.toUtc();
    expect(
      trailing,
      contains('${weekdays[local.weekday - 1]}, '
          '${date(local)} ${two(local.hour)}:${two(local.minute)}'),
    );
    expect(trailing,
        contains('UTC: ${date(utc)} ${two(utc.hour)}:${two(utc.minute)}Z'));
    expect(prompt, isNot(contains('documents tool')));
    expect(prompt, contains('coming later'));
    expect(prompt, contains('timer tool'));

    await server.close(force: true);
  });
}
