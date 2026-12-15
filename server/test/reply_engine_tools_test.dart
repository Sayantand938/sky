import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:test/test.dart';

class _EchoTool implements AssistantTool {
  int calls = 0;

  @override
  String get name => 'echo';

  @override
  String get description => 'Echo text';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
        },
        'required': ['text'],
      };

  @override
  Future<String> call(Map<String, Object?> arguments) async {
    calls++;
    return jsonEncode({'echo': arguments['text']});
  }
}

void main() {
  test('engine runs tool calls and sends results back to the model', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(body) as Map<String, Object?>;
      requests.add(decoded);
      final messages = decoded['messages'] as List;
      final Map<String, Object?> response;
      if (requests.length == 1) {
        response = {
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': 'Checking.',
                'tool_calls': [
                  {
                    'id': 'call_1',
                    'type': 'function',
                    'function': {
                      'name': 'echo',
                      'arguments': jsonEncode({'text': 'hi'}),
                    },
                  },
                ],
              },
            },
          ],
        };
      } else {
        final toolMessage = messages.last as Map;
        expect(toolMessage['role'], 'tool');
        expect(toolMessage['tool_call_id'], 'call_1');
        expect(toolMessage['content'], jsonEncode({'echo': 'hi'}));
        response = {
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Done.'},
            },
          ],
        };
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });

    final fixedNow = DateTime(2026, 12, 15, 10, 5);
    final tool = _EchoTool();
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => fixedNow,
      tools: [tool],
    );
    final reply = await engine.replyTo(
      [
        ChatMessage(
          id: 'u1',
          role: MessageRole.user,
          text: 'say hi',
          createdAt: DateTime.utc(2026, 12, 15),
        ),
      ],
      apiKey: 'test-key',
    );
    expect(reply.text, 'Done.');
    expect(tool.calls, 1);
    expect(requests, hasLength(2));
    expect(requests.first['tools'], isNotEmpty);
    expect(requests.last['tools'], isNotEmpty);
    expect(requests.last['tool_choice'], 'auto');

    final firstMessages =
        (requests.first['messages'] as List).cast<Map<String, Object?>>();
    final systemMessage = firstMessages.first;
    expect(systemMessage['role'], 'system');
    expect(systemMessage['content'] as String, isNot(contains('Current local time')));
    final trailingSystem = firstMessages.lastWhere(
      (message) => message['role'] == 'system',
    );
    final systemPrompt = trailingSystem['content'] as String;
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
    final expectedLocal = '${weekdays[local.weekday - 1]}, '
        '${date(local)} ${two(local.hour)}:${two(local.minute)}';
    final expectedUtc = '${date(utc)} ${two(utc.hour)}:${two(utc.minute)}Z';
    expect(systemPrompt, contains('Current local time: '));
    expect(systemPrompt, contains(expectedLocal));
    expect(systemPrompt, contains('UTC: $expectedUtc'));
    expect(systemPrompt, contains('ISO-8601 UTC'));
    expect(
      systemPrompt,
      contains(
        'use UTC dates by default unless the user explicitly asks for local time',
      ),
    );

    await server.close(force: true);
  });
}
