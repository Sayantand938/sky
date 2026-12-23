import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('memory confirmation', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_memory_test');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });


    test('destructive tool is blocked until the user confirms in chat', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya\n- Likes hiking');
      var round = 0;
      late List capturedMessages;
      late String systemPrompt;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1) {
          systemPrompt = (body['messages'] as List)[0]['content'] as String;
        }
        if (round == 1 || round == 3) {
          // Both runs: the model attempts the delete.
          return toolResponse('call-del', 'delete_memory_file', {
            'person': 'priya',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content':
                      round == 2
                          ? 'Should I delete priya.md? This cannot be undone.'
                          : 'Deleted.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: store,
      );

      // Run 1: she asks instead of deleting.
      final ask = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete priya please'),
      ]);
      expect(ask, contains('Should I delete'));
      expect(await store.read('priya'), isNotNull); // NOT deleted
      final blocked = capturedMessages.last as Map<String, dynamic>;
      expect(blocked['role'], 'tool');
      expect(blocked['content'], contains('BLOCKED'));
      // The prompt states the policy up front.
      expect(systemPrompt, contains('confirmation'));

      // Run 2: the user confirms in the thread — now it executes.
      final done = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete priya please'),
        msg(2, MessageAuthor.sky, ask),
        msg(3, MessageAuthor.me, 'yes'),
      ]);
      expect(done, 'Deleted.');
      expect(await store.read('priya'), isNull);
    });

    test('destructive tool stays blocked when the user denies', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya\n- Likes hiking');
      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1 || round == 3) {
          return toolResponse('call-del', 'delete_memory_file', {
            'person': 'priya',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content':
                      round == 2 ? 'Should I delete priya.md?' : 'Keeping it.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: store,
      );

      final ask = await backend.replyTo([
        msg(1, MessageAuthor.me, 'remove priya'),
      ]);
      final kept = await backend.replyTo([
        msg(1, MessageAuthor.me, 'remove priya'),
        msg(2, MessageAuthor.sky, ask),
        msg(3, MessageAuthor.me, 'no'),
      ]);
      expect(kept, 'Keeping it.');
      expect(await store.read('priya'), isNotNull); // still there
      // The retry after "no" was blocked again.
      final toolMsg = capturedMessages.last as Map<String, dynamic>;
      expect(toolMsg['content'], contains('BLOCKED'));
    });

    test('a random yes grants nothing when no delete was proposed', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya');
      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1) {
          return toolResponse('call-del', 'delete_memory_file', {
            'person': 'priya',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Asked.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: store,
      );

      // The user says "yes" up front, but Sky never asked — the
      // delete must still be blocked.
      await backend.replyTo([msg(1, MessageAuthor.me, 'yes')]);
      expect(await store.read('priya'), isNotNull);
      final toolMsg = capturedMessages.last as Map<String, dynamic>;
      expect(toolMsg['content'], contains('BLOCKED'));
    });

    test('confirmation works when she asked in text without a tool call', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya\n- Likes hiking');
      var round = 0;
      final client = MockClient((request) async {
        round++;
        if (round == 2) {
          // Run 2: after the user's yes, the model retries the delete.
          return toolResponse('call-del', 'delete_memory_file', {
            'person': 'priya',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content':
                      round == 1
                          ? 'Should I delete priya.md? This cannot be undone.'
                          : 'Deleted.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: store,
      );

      // Run 1: she asks in text — no tool call, nothing blocked yet.
      final ask = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete priya please'),
      ]);
      expect(ask, contains('Should I delete'));
      expect(await store.read('priya'), isNotNull);

      // Run 2: the user's yes grants the retry.
      final done = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete priya please'),
        msg(2, MessageAuthor.sky, ask),
        msg(3, MessageAuthor.me, 'yes'),
      ]);
      expect(done, 'Deleted.');
      expect(await store.read('priya'), isNull);
    });

  });
}
