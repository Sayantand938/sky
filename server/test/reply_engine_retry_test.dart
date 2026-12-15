import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

List<ChatMessage> _history() => [
      ChatMessage(
        id: 'u1',
        role: MessageRole.user,
        text: 'hello',
        createdAt: DateTime.utc(2026, 12, 15),
      ),
    ];

class _EchoTool implements AssistantTool {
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
  Future<String> call(Map<String, Object?> arguments) async =>
      jsonEncode({'echo': arguments['text']});
}

void main() {
  test('retries a 429 response after Retry-After then succeeds', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requests = 0;
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      requests++;
      if (requests == 1) {
        request.response.statusCode = 429;
        request.response.headers.set('retry-after', '0');
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'error': {'message': 'rate limited'},
        }));
      } else {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'OK.'},
              'finish_reason': 'stop',
            },
          ],
        }));
      }
      await request.response.close();
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      log: (_) {},
    );
    final reply = await engine.replyTo(_history(), apiKey: 'k');
    expect(reply.text, 'OK.');
    expect(requests, 2);
    await engine.close();
    await server.close(force: true);
  });

  test('retries a 503 before streaming and then streams the reply', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requests = 0;
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      requests++;
      if (requests == 1) {
        request.response.statusCode = 503;
        request.response.headers.set('retry-after', '0');
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'error': {'message': 'temporarily unavailable'},
        }));
        await request.response.close();
        return;
      }
      request.response.headers.contentType =
          ContentType('text', 'event-stream');
      request.response.write('data: ${jsonEncode({
            'choices': [
              {
                'delta': {'content': 'Retried.'},
                'finish_reason': 'stop',
              },
            ],
          })}\n\n');
      request.response.write('data: [DONE]\n\n');
      await request.response.close();
    });
    final deltas = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      log: (_) {},
    );
    final reply = await engine.replyTo(
      _history(),
      apiKey: 'k',
      sink: ReplySink(onDelta: deltas.add),
    );
    expect(reply.text, 'Retried.');
    expect(deltas.join(), 'Retried.');
    expect(requests, 2);
    await engine.close();
    await server.close(force: true);
  });

  test('does not retry a 400 response', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requests = 0;
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      requests++;
      request.response.statusCode = 400;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'error': {'message': 'bad request'},
      }));
      await request.response.close();
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      log: (_) {},
    );
    await expectLater(
      engine.replyTo(_history(), apiKey: 'k'),
      throwsA(isA<ReplyException>()),
    );
    expect(requests, 1);
    await engine.close();
    await server.close(force: true);
  });

  test('non-streaming reasoning is passed back as reasoning_content', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add(jsonDecode(body) as Map<String, Object?>);
      final Map<String, Object?> response;
      if (requests.length == 1) {
        response = {
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': 'Checking.',
                'reasoning': 'think about the echo',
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
              'finish_reason': 'tool_calls',
            },
          ],
        };
      } else {
        response = {
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Done.'},
              'finish_reason': 'stop',
            },
          ],
        };
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      tools: [_EchoTool()],
      log: (_) {},
    );
    final reply = await engine.replyTo(_history(), apiKey: 'k');
    expect(reply.text, 'Done.');
    expect(requests, hasLength(2));
    final messages =
        (requests.last['messages'] as List).cast<Map<String, Object?>>();
    final assistant = messages.firstWhere(
      (message) =>
          message['role'] == 'assistant' && message['tool_calls'] != null,
    );
    expect(assistant['reasoning_content'], 'think about the echo');
    expect(assistant['content'], 'Checking.');
    await engine.close();
    await server.close(force: true);
  });

  test('non-streaming finish_reason content_filter fails clearly', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      await utf8.decoder.bind(request).join();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': ''},
            'finish_reason': 'content_filter',
          },
        ],
      }));
      await request.response.close();
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      log: (_) {},
    );
    await expectLater(
      engine.replyTo(_history(), apiKey: 'k'),
      throwsA(
        isA<ReplyException>().having(
          (error) => error.message,
          'message',
          contains('content filter'),
        ),
      ),
    );
    await engine.close();
    await server.close(force: true);
  });
}
