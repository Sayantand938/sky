import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

class _EchoTool implements AssistantTool {
  @override
  String get name => 'echo';

  @override
  String get description => 'Echo text';

  @override
  Map<String, Object?> get parameters => const {'type': 'object'};

  @override
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'echo': arguments['text']});
}

void main() {
  test('engine logs usage from both cache token formats without content',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requests = 0;
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      requests++;
      final Map<String, Object?> response;
      if (requests == 1) {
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
                      'arguments': jsonEncode({'text': 'tool-secret'}),
                    },
                  },
                ],
              },
            },
          ],
          'usage': {
            'prompt_tokens': 100,
            'completion_tokens': 20,
            'prompt_tokens_details': {'cached_tokens': 30},
            'completion_tokens_details': {'reasoning_tokens': 4},
          },
        };
      } else {
        response = {
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Done.'},
            },
          ],
          'usage': {
            'prompt_tokens': 200,
            'completion_tokens': 30,
            'prompt_cache_hit_tokens': 70,
          },
        };
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });

    final logs = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime(2026, 12, 15, 10, 5),
      tools: [_EchoTool()],
      log: logs.add,
    );
    final reply = await engine.replyTo(
      [
        ChatMessage(
          id: 'u1',
          role: MessageRole.user,
          text: 'SUPER_SECRET_MESSAGE_TEXT',
          createdAt: DateTime.utc(2026, 12, 15),
        ),
      ],
      apiKey: 'test-key',
    );

    expect(reply.text, 'Done.');
    expect(logs, hasLength(1));
    final line = logs.single;
    expect(line, contains('prompt=300'));
    expect(line, contains('cached=100'));
    expect(line, contains('completion=50'));
    expect(line, contains('reasoning=4'));
    expect(line, contains('calls=2'));
    expect(line, contains('rounds=2'));
    expect(line, contains('tools=1'));
    expect(line, contains('tool_counts=[echo:1]'));
    expect(line, contains('ttft_ms=?'));
    expect(line, isNot(contains('SUPER_SECRET_MESSAGE_TEXT')));
    expect(line, isNot(contains('tool-secret')));

    await server.close(force: true);
  });

  test('engine logs call stats and the error when a reply fails', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      final bar = String.fromCharCode(0xFF5C);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'choices': [
          {
            'message': {
              'role': 'assistant',
              'content': '<$bar' 'DSML' '$bar calls> broken tool-secret',
            },
          },
        ],
        'usage': {
          'prompt_tokens': 100,
          'completion_tokens': 20,
          'prompt_tokens_details': {'cached_tokens': 30},
        },
      }));
      await request.response.close();
    });

    final logs = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime(2026, 12, 15, 10, 5),
      tools: [_EchoTool()],
      log: logs.add,
    );
    await expectLater(
      engine.replyTo(
        [
          ChatMessage(
            id: 'u1',
            role: MessageRole.user,
            text: 'SUPER_SECRET_MESSAGE_TEXT',
            createdAt: DateTime.utc(2026, 12, 15),
          ),
        ],
        apiKey: 'test-key',
      ),
      throwsA(isA<ReplyException>()),
    );

    expect(logs, hasLength(1));
    final line = logs.single;
    expect(line, startsWith('reply '));
    expect(line, contains('calls=3'));
    expect(line, contains('rounds=1'));
    expect(line, contains('tools=0'));
    expect(line, contains('prompt=300'));
    expect(line, contains('error="Sky returned an unreadable tool call."'));
    expect(line, isNot(contains('SUPER_SECRET_MESSAGE_TEXT')));
    expect(line, isNot(contains('tool-secret')));

    await engine.close();
    await server.close(force: true);
  });
}
