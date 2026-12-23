import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('memory', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_memory_test');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });


    test('loads memory files into the system prompt and offers the tool', () async {
      final store = MemoryStore(temp);
      await store.save('me', '# Me\n- Name: Sayantan');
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
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        memory: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'hello')]);

      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      final messages = body['messages'] as List;
      final system = messages[0]['content'] as String;
      expect(system, contains('Permanent memory'));
      expect(system, contains('Name: Sayantan'));
      expect(body['tools'], isNotNull);
    });

    test('executes save_person_memory and returns the final reply', () async {
      final store = MemoryStore(temp);
      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1) {
          // The model asks to save a memory file.
          return http.Response(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'role': 'assistant',
                    'content': null,
                    'tool_calls': [
                      {
                        'id': 'call1',
                        'type': 'function',
                        'function': {
                          'name': 'save_person_memory',
                          'arguments': jsonEncode({
                            'person': 'Priya',
                            'markdown': '# Priya\n- Likes hiking',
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
        // After the tool result, the model replies with text.
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Got it - I will remember Priya.',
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
        msg(1, MessageAuthor.me, 'Priya loves hiking'),
      ]);

      expect(reply, 'Got it - I will remember Priya.');

      // The tool wrote the file and rebuilt the index.
      final entries = await store.loadAll();
      expect(entries.map((e) => e.name), ['index.md', 'priya.md']);
      final priya = entries.firstWhere((e) => e.name == 'priya.md');
      expect(priya.content, contains('hiking'));
      final index = entries.firstWhere((e) => e.name == 'index.md');
      expect(index.content, contains('priya.md'));

      // The second request carried the tool result back to the model.
      final toolMessage = capturedMessages.last as Map<String, dynamic>;
      expect(toolMessage['role'], 'tool');
      expect(toolMessage['tool_call_id'], 'call1');
    });

    test('read_memory_file returns file content to the model', () async {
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
                        'id': 'call-read',
                        'type': 'function',
                        'function': {
                          'name': 'read_memory_file',
                          'arguments': jsonEncode({'person': 'priya'}),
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
                  'content': 'Priya likes hiking.',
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
        msg(1, MessageAuthor.me, 'what do you know about priya?'),
      ]);

      expect(reply, 'Priya likes hiking.');
      final toolMessage = capturedMessages.last as Map<String, dynamic>;
      expect(toolMessage['role'], 'tool');
      expect(toolMessage['content'], contains('Likes hiking'));
    });

    test('delete_memory_file removes the file and index entry', () async {
      final store = MemoryStore(temp);
      await store.save(
        'priya',
        '# Priya\n- Likes hiking',
        summary: 'Priya: friend',
      );
      var round = 0;
      final client = MockClient((request) async {
        round++;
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
                        'id': 'call-del',
                        'type': 'function',
                        'function': {
                          'name': 'delete_memory_file',
                          'arguments': jsonEncode({'person': 'priya'}),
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
                'message': {'role': 'assistant', 'content': 'Forgotten.'},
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
        // This test is about the delete execution itself, not the
        // confirmation flow — the gate has its own tests below.
        confirmationRequired: false,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'forget priya'),
      ]);

      expect(reply, 'Forgotten.');
      expect(await store.read('priya'), isNull);
      expect(await store.read('index'), isNot(contains('priya.md')));
    });

  });
}
