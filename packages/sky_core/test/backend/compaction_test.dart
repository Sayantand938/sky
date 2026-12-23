import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('compaction', () {
    test('replyTo sends earlierSummary ahead of the history',
        () async {
      late Map<String, dynamic> firstBody;
      var round = 0;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) firstBody = body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hi.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(apiKey: key, client: client);

      await backend.replyTo(
        [msg(1, MessageAuthor.me, 'recent message')],
        earlierSummary: 'We discussed the sky app.',
      );

      final messages = firstBody['messages'] as List;
      expect(messages, hasLength(3)); // system + summary + history
      expect(
        (messages[0] as Map<String, dynamic>)['role'],
        'system',
      );
      final summary = messages[1] as Map<String, dynamic>;
      expect(summary['role'], 'user');
      expect(
        summary['content'] as String,
        contains('We discussed the sky app.'),
      );
      expect(
        summary['content'] as String,
        contains('compacted'),
      );
      expect(
        (messages[2] as Map<String, dynamic>)['content'],
        'recent message',
      );
    });

    test('replyTo without a summary sends no synthetic message',
        () async {
      late Map<String, dynamic> firstBody;
      var round = 0;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) firstBody = body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hi.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(apiKey: key, client: client);

      await backend.replyTo([msg(1, MessageAuthor.me, 'hello')]);

      final messages = firstBody['messages'] as List;
      expect(messages, hasLength(2)); // system + history only
    });

    test('summarizeHistory sends the compaction prompt, no tools',
        () async {
      late Map<String, dynamic> firstBody;
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        firstBody = body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': '- User likes biriyani\n- Sky app in progress',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(apiKey: key, client: client);

      final summary = await backend.summarizeHistory(
        [
          msg(1, MessageAuthor.me, 'I love biriyani'),
          msg(2, MessageAuthor.sky, 'noted!'),
        ],
        previousSummary: 'Earlier: user joined the gym.',
      );

      expect(summary, contains('biriyani'));
      final body = firstBody;
      expect(body['max_tokens'], 2000);
      expect(body['tools'], isEmpty);
      final messages = body['messages'] as List;
      final system = (messages.first as Map<String, dynamic>)['content']
          as String;
      expect(system, contains('running summary'));
      // Previous summary is folded in.
      expect(
        messages.any((m) {
          final content = (m as Map<String, dynamic>)['content'];
          return content is String &&
              content.contains('joined the gym');
        }),
        isTrue,
      );
    });

    test('memory files are capped per turn with a read pointer',
        () async {
      final temp = await Directory.systemTemp.createTemp(
        'backend_compaction_test',
      );
      addTearDown(() => temp.delete(recursive: true));
      final memory = MemoryStore(temp);
      // index.md is written by save(); make one huge file and one
      // small file.
      await memory.save('huge', '# Huge\n${'x' * 40000}');
      await memory.save('small', '# Small\ntiny file');

      late Map<String, dynamic> firstBody;
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        firstBody = body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hi.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: memory,
        memoryFileCapTokens: 2000, // tiny cap for the test
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'hi')]);

      final messages = firstBody['messages'] as List;
      final system = (messages.first as Map<String, dynamic>)['content']
          as String;
      // The small file loads in full.
      expect(system, contains('tiny file'));
      // The huge file is truncated with a pointer, not loaded whole.
      expect(system, contains('truncated to save context'));
      expect(system, contains('read_memory_file(huge.md)'));
      expect(system.length, lessThan(40000));
      // The index still lists both files.
      expect(system, contains('huge.md'));
      expect(system, contains('small.md'));
      // The prompt tells her to maintain me.md organically.
      expect(system, contains('me.md is your permanent memory'));
    });
  });
}
