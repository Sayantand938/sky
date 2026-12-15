import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

class _EchoTool implements AssistantTool {
  @override
  String get name => 'echo';

  @override
  String get description => 'Echo text';

  @override
  Map<String, Object?> get parameters => const {
        'type': 'object',
        'properties': {
          'text': {'type': 'string'},
        },
        'required': ['text'],
      };

  @override
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'echo': arguments['text']});
}

List<ChatMessage> _history() => [
      ChatMessage(
        id: 'u1',
        role: MessageRole.user,
        text: 'say hi',
        createdAt: DateTime.utc(2026, 12, 15),
      ),
    ];

Future<HttpServer> _serve(
  List<Map<String, Object?>> requests,
  Map<String, Object?> Function(int index, Map<String, Object?> request)
      respond,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    final body = await utf8.decoder.bind(request).join();
    final decoded = jsonDecode(body) as Map<String, Object?>;
    final index = requests.length;
    requests.add(decoded);
    final response = respond(index, decoded);
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(response));
    await request.response.close();
  });
  return server;
}

Map<String, Object?> _plain(String text) => {
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text},
        },
      ],
    };

void main() {
  test('static prefix and tools are stable and requests are strict prefixes',
      () async {
    final requests = <Map<String, Object?>>[];
    final server = await _serve(requests, (index, request) {
      final messages = (request['messages'] as List).cast<Map>();
      if (index.isEven && messages.every((m) => m['role'] != 'tool')) {
        return {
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
      }
      return _plain('Done.');
    });
    var clock = DateTime(2026, 12, 15, 10, 5);
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => clock,
      tools: [_EchoTool()],
      log: (_) {},
    );
    final first = await engine.replyTo(_history(), apiKey: 'test');
    expect(first.text, 'Done.');
    expect(requests, hasLength(2));
    final firstMessages = (requests[0]['messages'] as List).cast<Map>();
    final secondMessages = (requests[1]['messages'] as List).cast<Map>();
    expect(firstMessages[0], equals(secondMessages[0]));
    expect(jsonEncode(requests[0]['tools']), jsonEncode(requests[1]['tools']));
    for (var i = 0; i < firstMessages.length; i++) {
      expect(secondMessages[i], equals(firstMessages[i]));
    }
    expect(secondMessages.length, greaterThan(firstMessages.length));
    expect(
      jsonEncode(firstMessages[0]['content']),
      isNot(contains('Current local time')),
    );
    final trailing = firstMessages.lastWhere((m) => m['role'] == 'system');
    expect(trailing['content'], contains('Current local time: '));
    expect(firstMessages[1]['content'], 'say hi');

    clock = clock.add(const Duration(minutes: 10));
    final requestsBefore = requests.length;
    await engine.replyTo(_history(), apiKey: 'test');
    expect(requests.length, greaterThan(requestsBefore));
    final laterFirst =
        (requests[requestsBefore]['messages'] as List).first as Map;
    expect(laterFirst, equals(firstMessages[0]));
    expect(
      jsonEncode(requests[requestsBefore]['tools']),
      jsonEncode(requests[0]['tools']),
    );
    await engine.close();
    await server.close(force: true);
  });

  test('forced final call omits tools and nudges a final answer', () async {
    final requests = <Map<String, Object?>>[];
    final server = await _serve(requests, (index, request) {
      if (index < 6) {
        return {
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': 'Checking.',
                'tool_calls': [
                  {
                    'id': 'call_$index',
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
      }
      return _plain('Final.');
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime(2026, 12, 15, 10, 5),
      tools: [_EchoTool()],
      log: (_) {},
    );
    final result = await engine.replyTo(_history(), apiKey: 'test');
    expect(result.text, 'Final.');
    expect(requests, hasLength(7));
    for (var i = 0; i < 6; i++) {
      expect(requests[i]['tool_choice'], 'auto');
    }
    expect(requests[6].containsKey('tools'), isFalse);
    expect(requests[6].containsKey('tool_choice'), isFalse);
    final finalMessages = (requests[6]['messages'] as List).cast<Map>();
    expect(
      finalMessages.last['content'],
      contains('Tool budget is exhausted'),
    );
    await engine.close();
    await server.close(force: true);
  });

  test('fallback flag puts context in last user message payload only',
      () async {
    final requests = <Map<String, Object?>>[];
    final server = await _serve(requests, (_, __) => _plain('OK.'));
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime(2026, 12, 15, 10, 5),
      tools: [_EchoTool()],
      contextAsTrailingSystem: false,
      log: (_) {},
    );
    final history = _history();
    final result = await engine.replyTo(history, apiKey: 'test');
    expect(result.text, 'OK.');
    final messages = (requests.single['messages'] as List).cast<Map>();
    expect(messages.where((m) => m['role'] == 'system'), hasLength(1));
    final user = messages.last;
    expect(user['role'], 'user');
    expect(user['content'], startsWith('[Context]\n'));
    expect(user['content'], contains('Current local time: '));
    expect(user['content'], endsWith('\n\nsay hi'));
    expect(history.single.text, 'say hi');
    await engine.close();
    await server.close(force: true);
  });

  test('keep-alive serves two replies and close completes', () async {
    var index = 0;
    final server = await _serve([], (_, __) => _plain('Reply ${++index}.'));
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime(2026, 12, 15, 10, 5),
      log: (_) {},
    );
    expect((await engine.replyTo(_history(), apiKey: 'k')).text, 'Reply 1.');
    expect((await engine.replyTo(_history(), apiKey: 'k')).text, 'Reply 2.');
    await engine.close();
    await server.close(force: true);
  });
}
