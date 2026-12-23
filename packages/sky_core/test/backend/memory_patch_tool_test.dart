import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('memory patch tool', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_memory_test');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });


    test('patch_memory_file applies a surgical edit', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya\n- Role: designer\n- Likes hiking');
      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1) {
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'call-patch',
                        'type': 'function',
                        'function': {
                          'name': 'patch_memory_file',
                          'arguments': jsonEncode({
                            'person': 'priya',
                            'patch': '<<<<<<< SEARCH\n- Role: designer\n=======\n- Role: engineer\n>>>>>>> REPLACE',
                          }),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Updated.',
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

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'priya is an engineer now'),
      ]);

      expect(reply, 'Updated.');
      // Only the targeted line changed — the rest is untouched.
      expect(
        await store.read('priya'),
        '# Priya\n- Role: engineer\n- Likes hiking',
      );
      final toolMessage = capturedMessages.last as Map<String, dynamic>;
      expect(toolMessage['role'], 'tool');
      expect(toolMessage['content'], 'Patched priya.md');
    });

    test('patch_memory_file returns patch errors to the model', () async {
      final store = MemoryStore(temp);
      await store.save('priya', '# Priya\n- Likes hiking');
      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1) {
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'call-bad-patch',
                        'type': 'function',
                        'function': {
                          'name': 'patch_memory_file',
                          'arguments': jsonEncode({
                            'person': 'priya',
                            'patch': '<<<<<<< SEARCH\n- Role: designer\n=======\n- Role: engineer\n>>>>>>> REPLACE',
                          }),
                        },
                      },
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Could not patch.',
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

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'priya is an engineer now'),
      ]);

      expect(reply, 'Could not patch.');
      final toolMessage = capturedMessages.last as Map<String, dynamic>;
      expect(toolMessage['content'], contains('Error: SEARCH text not found'));
      // The failed patch left the file unchanged.
      expect(await store.read('priya'), '# Priya\n- Likes hiking');
    });
  });
}
