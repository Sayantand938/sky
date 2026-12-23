import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  test('maps history to roles and returns the text block', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'role': 'assistant',
                // Reasoning-model shape: thinking block + text block.
                'content': [
                  {
                    'type': 'thinking',
                    'thinking': [
                      {'type': 'text', 'text': 'reasoning...'},
                    ],
                  },
                  {'type': 'text', 'text': 'pong'},
                ],
              },
            },
          ],
        }),
        200,
      );
    });
    final backend = MistralSkyBackend(apiKey: key, client: client);

    final reply = await backend.replyTo([
      msg(1, MessageAuthor.me, 'ping'),
      msg(2, MessageAuthor.sky, 'hey'),
      msg(3, MessageAuthor.me, 'ping again'),
    ]);

    expect(reply, 'pong');
    expect(captured.headers['Authorization'], 'Bearer $key');

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['model'], 'mistral-5-nano');
    final messages = body['messages'] as List;
    expect(messages.length, 4); // system prompt + 3 history entries
    expect(messages[0]['role'], 'system');
    expect(messages[1], {'role': 'user', 'content': 'ping'});
    expect(messages[2], {'role': 'assistant', 'content': 'hey'});
    expect(messages[3], {'role': 'user', 'content': 'ping again'});
  });
  test('accepts plain-string content', () async {
    final backend = MistralSkyBackend(
      apiKey: key,
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'hello'},
              },
            ],
          }),
          200,
        ),
      ),
    );

    expect(await backend.replyTo([msg(1, MessageAuthor.me, 'hi')]), 'hello');
  });
  test('default prompt instructs human-style texting with delimiter', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'hi'},
            },
          ],
        }),
        200,
      );
    });
    final backend = MistralSkyBackend(apiKey: key, client: client);

    await backend.replyTo([msg(1, MessageAuthor.me, 'hello')]);

    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    final system = (body['messages'] as List)[0]['content'] as String;
    expect(system, contains(messageDelimiter));
    expect(system, contains('short'));
  });
  test('401 throws ChatAuthFailure', () async {
    final backend = MistralSkyBackend(
      apiKey: key,
      client: MockClient((_) async => http.Response('{}', 401)),
    );

    await expectLater(
      backend.replyTo([msg(1, MessageAuthor.me, 'hi')]),
      throwsA(isA<ChatAuthFailure>()),
    );
  });
  test('429 throws ChatRateLimitFailure', () async {
    final backend = MistralSkyBackend(
      apiKey: key,
      client: MockClient((_) async => http.Response('{}', 429)),
    );

    await expectLater(
      backend.replyTo([msg(1, MessageAuthor.me, 'hi')]),
      throwsA(isA<ChatRateLimitFailure>()),
    );
  });
  test('500 throws ChatServerFailure', () async {
    final backend = MistralSkyBackend(
      apiKey: key,
      client: MockClient((_) async => http.Response('{}', 500)),
    );

    await expectLater(
      backend.replyTo([msg(1, MessageAuthor.me, 'hi')]),
      throwsA(isA<ChatServerFailure>()),
    );
  });
  test('malformed body throws ChatServerFailure', () async {
    final backend = MistralSkyBackend(
      apiKey: key,
      client: MockClient((_) async => http.Response('not json', 200)),
    );

    await expectLater(
      backend.replyTo([msg(1, MessageAuthor.me, 'hi')]),
      throwsA(isA<ChatServerFailure>()),
    );
  });
  test('briefing sends the initiative prompt and returns her text', () async {
    late http.Request captured;
    final client = MockClient((request) async {
      captured = request;
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': 'You have 2 open tasks.',
              },
            },
          ],
        }),
        200,
      );
    });
    final backend = MistralSkyBackend(apiKey: key, client: client);

    final text = await backend.briefing();

    expect(text, 'You have 2 open tasks.');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    final messages = body['messages'] as List;
    // One user-role message carrying the briefing instruction.
    expect(messages.length, 2); // system + the briefing instruction
    final instruction = messages[1] as Map<String, dynamic>;
    expect(instruction['role'], 'user');
    expect(instruction['content'], briefingPrompt);
  });
  group('byok (no embedded key)', () {
    test('empty api key fails with a friendly auth failure', () async {
      final backend = MistralSkyBackend(
        apiKey: '',
        client: MockClient((request) async {
          fail('no HTTP request should be made without a key');
        }),
      );

      await expectLater(
        backend.replyTo([msg(1, MessageAuthor.me, 'hi')]),
        throwsA(
          isA<ChatAuthFailure>().having(
            (f) => f.message,
            'message',
            contains('No API key yet'),
          ),
        ),
      );
    });

    test('whitespace-only key and briefing fail the same way', () async {
      final backend = MistralSkyBackend(
        apiKey: '   ',
        client: MockClient(
          (request) async => http.Response('{}', 500),
        ),
      );

      await expectLater(
        backend.briefing(),
        throwsA(isA<ChatAuthFailure>()),
      );
    });
  });
}
