import 'dart:convert';
import 'dart:io';

import 'package:sky_core/src/domain/assistant_tool.dart';
import 'package:sky_core/src/domain/chat_message.dart';
import 'package:sky_core/src/domain/reply_engine.dart';
import 'package:sky_core/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:test/test.dart';

class _EchoTool implements AssistantTool {
  final List<Map<String, Object?>> calls = [];
  @override
  String get name => 'echo';
  @override
  String get description => 'Echo';
  @override
  Map<String, Object?> get parameters => const {'type': 'object'};
  @override
  Future<String> call(Map<String, Object?> arguments) async {
    calls.add(arguments);
    return jsonEncode({'echo': arguments['text']});
  }
}

Future<void> _sse(HttpResponse response, List<String> events) async {
  response.headers.contentType = ContentType('text', 'event-stream');
  for (final event in events) {
    response.write(event);
    await response.flush();
  }
  await response.close();
}

String _data(Object data) => 'data: ${jsonEncode(data)}\n\n';

List<ChatMessage> _history(String text) => [
      ChatMessage(
        id: 'u1',
        role: MessageRole.user,
        text: text,
        createdAt: DateTime.utc(2026, 12, 15),
      ),
    ];

void main() {
  test('streams deltas, assembles split tool args, parses usage and ttft',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(body) as Map<String, Object?>;
      requests.add(decoded);
      if (requests.length == 1) {
        await _sse(request.response, [
          _data({
            'choices': [
              {
                'delta': {'reasoning_content': 'plan '},
              },
            ],
          }),
          _data({
            'choices': [
              {
                'delta': {'reasoning_content': 'thinking'},
              },
            ],
          }),
          _data({
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'id': 'call_1',
                      'function': {'name': 'echo', 'arguments': '{"te'},
                    },
                  ],
                },
              },
            ],
          }),
          _data({
            'choices': [
              {
                'delta': {
                  'tool_calls': [
                    {
                      'index': 0,
                      'function': {'arguments': 'xt":"hi"}'},
                    },
                  ],
                },
              },
            ],
          }),
          _data({
            'usage': {
              'prompt_tokens': 100,
              'completion_tokens': 5,
              'prompt_tokens_details': {'cached_tokens': 40},
            },
          }),
          'data: [DONE]\n\n',
        ]);
      } else {
        await _sse(request.response, [
          _data({
            'choices': [
              {
                'delta': {'content': 'Do'},
              },
            ],
          }),
          _data({
            'choices': [
              {
                'delta': {'content': 'ne.'},
              },
            ],
          }),
          _data({
            'usage': {
              'prompt_tokens': 120,
              'completion_tokens': 3,
              'prompt_cache_hit_tokens': 90,
            },
          }),
          'data: [DONE]\n\n',
        ]);
      }
    });
    final tool = _EchoTool();
    final logs = <String>[];
    final deltas = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      tools: [tool],
      log: logs.add,
    );
    final result = await engine.replyTo(
      _history('say hi'),
      apiKey: 'k',
      sink: ReplySink(onDelta: deltas.add),
    );
    expect(result.text, 'Done.');
    expect(tool.calls, [
      {'text': 'hi'},
    ]);
    expect(deltas.join(), 'Done.');
    expect(requests, hasLength(2));
    expect(requests.first['stream'], true);
    expect(requests.first['stream_options'], {'include_usage': true});
    final secondMessages =
        (requests[1]['messages'] as List).cast<Map<String, Object?>>();
    expect(
      secondMessages.any((m) =>
          m['role'] == 'tool' && m['content'] == jsonEncode({'echo': 'hi'})),
      isTrue,
    );
    final assistant =
        secondMessages.firstWhere((message) => message['role'] == 'assistant');
    expect(assistant['reasoning_content'], 'plan thinking');
    final line = logs.single;
    expect(line, contains('calls=2'));
    expect(line, contains('prompt=220'));
    expect(line, contains('cached=130'));
    expect(line, isNot(contains('ttft_ms=?')));
    await engine.close();
    await server.close(force: true);
  });

  test('sends model and reasoning_effort for the chosen model', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add(jsonDecode(body) as Map<String, Object?>);
      await _sse(request.response, [
        _data({
          'choices': [
            {
              'delta': {'content': 'Hi'},
            },
          ],
        }),
        'data: [DONE]\n\n',
      ]);
    });
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
    );
    final sink = ReplySink(onDelta: (_) {});
    await engine.replyTo(
      _history('hi'),
      apiKey: 'k',
      model: 'muse-ember-1.1',
      sink: sink,
    );
    expect(requests.single['model'], 'muse-ember-1.1');
    expect(requests.single['reasoning_effort'], 'xhigh');

    await engine.replyTo(_history('hi again'), apiKey: 'k', sink: sink);
    expect(requests[1]['model'], 'deepseek-v4.1-flash');
    expect(requests[1]['reasoning_effort'], 'high');

    await engine.replyTo(
      _history('hi once more'),
      apiKey: 'k',
      model: 'some-other-model',
      sink: sink,
    );
    expect(requests[2]['model'], 'some-other-model');
    expect(requests[2].containsKey('reasoning_effort'), isFalse);

    await engine.close();
    await server.close(force: true);
  });

  test('stream_options rejection retries once without it', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requests = <Map<String, Object?>>[];
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(body) as Map<String, Object?>;
      requests.add(decoded);
      if (decoded.containsKey('stream_options')) {
        request.response.statusCode = 400;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({
          'error': {'message': 'Unsupported parameter: stream_options'},
        }));
        await request.response.close();
      } else {
        await _sse(request.response, [
          _data({
            'choices': [
              {
                'delta': {'content': 'Fallback.'},
              },
            ],
          }),
          'data: [DONE]\n\n',
        ]);
      }
    });
    final logs = <String>[];
    final engine = OpenCodeGoReplyEngine(
      baseUrl: 'http://${server.address.host}:${server.port}',
      now: () => DateTime.utc(2026, 12, 15, 10),
      log: logs.add,
    );
    final result = await engine.replyTo(
      _history('hi'),
      apiKey: 'k',
      sink: ReplySink(onDelta: (_) {}),
    );
    expect(result.text, 'Fallback.');
    expect(requests, hasLength(2));
    expect(requests.first.containsKey('stream_options'), isTrue);
    expect(requests.last.containsKey('stream_options'), isFalse);
    expect(logs.single, contains('prompt=?'));
    await engine.close();
    await server.close(force: true);
  });
}
