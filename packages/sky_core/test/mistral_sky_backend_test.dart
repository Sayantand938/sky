import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

/// A mock API response whose assistant message makes one tool call.
http.Response toolResponse(
  String id,
  String name,
  Map<String, Object?> args,
) => http.Response(
  jsonEncode({
    'choices': [
      {
        'message': {
          'role': 'assistant',
          'content': null,
          'tool_calls': [
            {
              'id': id,
              'type': 'function',
              'function': {'name': name, 'arguments': jsonEncode(args)},
            },
          ],
        },
      },
    ],
  }),
  200,
);

void main() {
  const key = 'test-key';

  ChatMessage msg(int id, MessageAuthor author, String text) => ChatMessage(
    id: id,
    author: author,
    text: text,
    sentAt: DateTime.utc(2026, 1, 1),
  );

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
    expect(instruction['content'], MistralSkyBackend.briefingPrompt);
  });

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

  group('tasks', () {
    late Directory temp;
    late File taskFile;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_tasks_test');
      taskFile = File('${temp.path}/tasks.json');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    http.Response toolResponse(
      String id,
      String name,
      Map<String, Object?> args,
    ) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {
              'role': 'assistant',
              'content': null,
              'tool_calls': [
                {
                  'id': id,
                  'type': 'function',
                  'function': {
                    'name': name,
                    'arguments': jsonEncode(args),
                  },
                },
              ],
            },
          },
        ],
      }),
      200,
    );

    test('add_task and complete_task drive the task list', () async {
      final store = TaskStore(taskFile);
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_task', {
              'title': 'Buy groceries',
            });
          case 2:
            return toolResponse('call-done', 'complete_task', {'id': 1});
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'All organized.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'organize my errands'),
      ]);

      expect(reply, 'All organized.');
      expect(toolResults, contains('Added task #1: Buy groceries'));
      expect(toolResults, contains('Completed task #1'));
      final tasks = await store.loadAll();
      expect(tasks.length, 1);
      expect(tasks.first.done, isTrue);
    });

    test('unknown task id comes back as an error string', () async {
      final store = TaskStore(taskFile);
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-complete', 'complete_task', {'id': 42});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hmm.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'finish task 42'),
      ]);

      expect(reply, 'Hmm.');
      expect(toolResults, contains('Error: no task #42'));
    });

    test('add_task accepts due, priority and note', () async {
      final store = TaskStore(taskFile);
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-add', 'add_task', {
            'title': 'Finish report',
            'due': '2026-12-24',
            'priority': 'high',
            'note': 'Send to Priya first',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Added.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'add it')]);

      expect(
        toolResults,
        contains(
          'Added task #1: Finish report '
          '(due 2026-12-24, high) — Send to Priya first',
        ),
      );
      final task = (await store.loadAll()).single;
      expect(task.due, '2026-12-24');
      expect(task.priority, 'high');
      expect(task.note, 'Send to Priya first');
    });

    test('add_task rejects a malformed due date', () async {
      final store = TaskStore(taskFile);
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-add', 'add_task', {
            'title': 'x',
            'due': 'tomorrow',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Okay.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'add it')]);

      expect(toolResults, contains('Error: due must be YYYY-MM-DD'));
    });

    test('list_tasks marks overdue and due-today tasks', () async {
      final store = TaskStore(taskFile);
      final today = DateTime.now();
      final todayKey =
          '${today.year}-${today.month.toString().padLeft(2, '0')}'
          '-${today.day.toString().padLeft(2, '0')}';
      final yesterday = today.subtract(const Duration(days: 1));
      final yesterdayKey =
          '${yesterday.year}-'
          '${yesterday.month.toString().padLeft(2, '0')}-'
          '${yesterday.day.toString().padLeft(2, '0')}';
      final tomorrow = today.add(const Duration(days: 1));
      final tomorrowKey =
          '${tomorrow.year}-'
          '${tomorrow.month.toString().padLeft(2, '0')}-'
          '${tomorrow.day.toString().padLeft(2, '0')}';
      await store.add('Old task', due: yesterdayKey);
      await store.add('Today task', due: todayKey, priority: 'high');
      await store.add('Future task', due: tomorrowKey);
      await store.add('No date task');

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-list', 'list_tasks', {});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Listed.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'list')]);

      final output = toolResults.single;
      expect(output, contains('#1 [ ] Old task (due $yesterdayKey, OVERDUE)'));
      expect(
        output,
        contains('#2 [ ] Today task (due $todayKey, high, DUE TODAY)'),
      );
      expect(output, contains('#3 [ ] Future task (due $tomorrowKey)'));
      expect(output, contains('#4 [ ] No date task'));
    });

    test('list_tasks filters by status and due range', () async {
      final store = TaskStore(taskFile);
      await store.add('Open one', due: '2026-12-24');
      await store.add('Open two', due: '2026-12-30');
      await store.add('Done one', due: '2026-12-24');
      await store.complete(3);

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-list', 'list_tasks', {
              'status': 'open',
              'due_from': '2026-12-25',
              'due_to': '2026-12-31',
            });
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Listed.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'list')]);

      final output = toolResults.single;
      expect(output, contains('#2 [ ] Open two'));
      expect(output, isNot(contains('Open one')));
      expect(output, isNot(contains('Done one')));
    });

    test('update_task reschedules a task', () async {
      final store = TaskStore(taskFile);
      await store.add('Dentist', due: '2026-12-20');

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-update', 'update_task', {
            'id': 1,
            'due': '2026-12-27',
            'priority': 'high',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Moved.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([
        msg(1, MessageAuthor.me, 'move the dentist to the 27th'),
      ]);

      expect(toolResults, contains('Updated task #1'));
      final task = (await store.loadAll()).single;
      expect(task.due, '2026-12-27');
      expect(task.priority, 'high');
    });

    test('update_task on an unknown id errors', () async {
      final store = TaskStore(taskFile);
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-update', 'update_task', {
            'id': 42,
            'due': '2026-12-27',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hmm.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        tasks: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'update')]);

      expect(toolResults, contains('Error: no task #42'));
    });
  });

  group('journal', () {
    late Directory temp;
    late JournalStore store;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_journal_test');
      store = JournalStore(Directory('${temp.path}/journal'));
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('add_journal_entry writes the day file, read_journal returns it', () async {
      var round = 0;
      final toolResults = <String>[];
      late Map<String, dynamic> firstBody;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) firstBody = body;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_journal_entry', {
              'text': 'Started building Sky.',
              'author': 'sky',
              'date': '2026-12-23',
            });
          case 2:
            return toolResponse('call-read', 'read_journal', {
              'date': '2026-12-23',
            });
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Journaled.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'journal this'),
      ]);

      expect(reply, 'Journaled.');
      expect(toolResults, contains('Added journal entry #1 to 2026-12-23'));
      expect(
        toolResults.any((r) => r.contains('Started building Sky.')),
        isTrue,
      );

      final content = await store.readDay(DateTime(2026, 12, 23));
      expect(content, contains(' - Sky'));
      expect(content, contains('Started building Sky.'));

      // The system prompt carries the journal instructions.
      final messages = firstBody['messages'] as List;
      final system =
          (messages.first as Map<String, dynamic>)['content'] as String;
      expect(system, contains('# Journal'));
    });

    test('a malformed date comes back as an error string', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-add', 'add_journal_entry', {
            'text': 'x',
            'author': 'sky',
            'date': 'yesterday',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Okay.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'journal this'),
      ]);

      expect(reply, 'Okay.');
      expect(toolResults, contains('Error: date must be YYYY-MM-DD'));
    });

    test('add_journal_entry passes tags through to the store',
        () async {
      var round = 0;
      final client = MockClient((request) async {
        round++;
        if (round == 1) {
          return toolResponse('call-add', 'add_journal_entry', {
            'text': 'Ate biriyani at the marriage function.',
            'author': 'me',
            'date': '2026-12-23',
            'tags': ['marriage', 'food'],
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Noted.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'journal this')]);

      final entries = await store.loadAll();
      expect(entries.single.tags, ['marriage', 'food']);
    });

    test('search_journal returns matching entries newest first',
        () async {
      await store.addEntry(
        DateTime(2026, 11, 2),
        JournalStore.authorMe,
        'Marriage function, biriyani everywhere.',
        at: DateTime(2026, 11, 2, 21),
        tags: ['marriage', 'food'],
      );
      await store.addEntry(
        DateTime(2026, 12, 10),
        JournalStore.authorMe,
        'Engagement dinner.',
        at: DateTime(2026, 12, 10, 22),
        tags: ['family', 'food'],
      );

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-search', 'search_journal', {
            'tags': ['food'],
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Found.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      await backend.replyTo([
        msg(1, MessageAuthor.me, 'when did I last eat out?'),
      ]);

      final result = toolResults.single;
      expect(result, contains('2026-12-10'));
      expect(result, contains('2026-11-02'));
      // Newest first.
      expect(
        result.indexOf('2026-12-10') < result.indexOf('2026-11-02'),
        isTrue,
      );
      expect(result, contains('tags: family, food'));
      expect(result, contains('[Me]'));
    });

    test('search_journal with no matches says so', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-search', 'search_journal', {
            'query': 'nonexistent',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'None.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'search')]);

      expect(
        toolResults,
        contains('No matching journal entries.'),
      );
    });

    test('search_journal rejects a malformed date range', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-search', 'search_journal', {
            'from': 'yesterday',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Okay.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'search')]);

      expect(toolResults, contains('Error: from must be YYYY-MM-DD'));
    });

    test('jq_query accepts the journal_entries file', () async {
      await store.addEntry(
        DateTime(2026, 12, 23),
        JournalStore.authorMe,
        'Biriyani night.',
        at: DateTime(2026, 12, 23, 14, 32),
        tags: ['food'],
      );
      final calls = <List<String>>[];
      final fakeJq = JqRunner(
        runner: (executable, arguments) async {
          calls.add([executable, ...arguments]);
          return const JqProcessResult(
            exitCode: 0,
            stdout: '{"date": "2026-12-23"}\n',
            stderr: '',
          );
        },
      );

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-jq', 'jq_query', {
            'file': 'journal_entries',
            'filter': '.entries[] | select(.tags[] == "food")',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Done.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
        jq: fakeJq,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'query')]);

      expect(toolResults, contains('{"date": "2026-12-23"}'));
      expect(calls.single[1], '.entries[] | select(.tags[] == "food")');
      expect(calls.single[2], store.file.path);
    });
  });

  group('notebook', () {
    late Directory temp;
    late NotebookStore store;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_notebook_test');
      store = NotebookStore(File('${temp.path}/notebook.md'));
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('write_notebook appends and read_notebook returns it',
        () async {
      var round = 0;
      final toolResults = <String>[];
      late Map<String, dynamic> firstBody;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) firstBody = body;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-write', 'write_notebook', {
              'text': 'a little secret\n',
            });
          case 2:
            return toolResponse('call-read', 'read_notebook', {});
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Noted.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        notebook: store,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'jot something down'),
      ]);

      expect(reply, 'Noted.');
      expect(toolResults, contains('Added to your notebook.'));
      expect(
        toolResults.any((r) => r.contains('a little secret')),
        isTrue,
      );
      expect(await store.read(), 'a little secret\n');

      // The system prompt carries the private-notebook framing.
      final messages = firstBody['messages'] as List;
      final system =
          (messages.first as Map<String, dynamic>)['content'] as String;
      expect(system, contains('# Your private notebook'));
      expect(system, contains('yours alone'));
    });

    test('write_notebook overwrite replaces the content', () async {
      await store.append('old\n');
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-write', 'write_notebook', {
            'text': 'new\n',
            'mode': 'overwrite',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Done.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        notebook: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'rewrite')]);

      expect(toolResults, contains('Notebook overwritten.'));
      expect(await store.read(), 'new\n');
    });

    test('read_notebook on an empty notebook says so', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-read', 'read_notebook', {});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Okay.'},
              },
            ],
          }),
          200,
        );
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        notebook: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'read')]);

      expect(toolResults, contains('(Your notebook is empty.)'));
    });

    test('write_notebook rejects a bad mode and empty text', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-write', 'write_notebook', {
              'text': 'x',
              'mode': 'appendish',
            });
          case 2:
            return toolResponse('call-write', 'write_notebook', {
              'text': '  ',
            });
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Okay.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        notebook: store,
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'write')]);

      expect(
        toolResults,
        contains('Error: mode must be append or overwrite'),
      );
      expect(toolResults, contains('Error: text is required'));
    });
  });

  group('batching', () {
    test('multiple tool calls in one response all execute',
        () async {
      final temp = await Directory.systemTemp.createTemp(
        'backend_batching_test',
      );
      addTearDown(() => temp.delete(recursive: true));
      final tasks = TaskStore(File('${temp.path}/tasks.json'));

      http.Response batchedResponse() => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'role': 'assistant',
                'content': null,
                'tool_calls': [
                  {
                    'id': 'call-calc',
                    'type': 'function',
                    'function': {
                      'name': 'calculate',
                      'arguments': jsonEncode({
                        'expression': '1+1',
                      }),
                    },
                  },
                  {
                    'id': 'call-task',
                    'type': 'function',
                    'function': {
                      'name': 'add_task',
                      'arguments': jsonEncode({
                        'title': 'Batched task',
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

      var round = 0;
      late Map<String, dynamic> secondBody;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) return batchedResponse();
        secondBody = body;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Both done.',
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
        tasks: tasks,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'do both'),
      ]);

      expect(reply, 'Both done.');
      // Both tools actually ran.
      expect((await tasks.loadAll()).single.title, 'Batched task');

      // The follow-up request carries the assistant message with
      // both calls plus one tool result per call, ids matched.
      final messages = secondBody['messages'] as List;
      final toolResults = messages
          .whereType<Map<String, dynamic>>()
          .where((m) => m['role'] == 'tool')
          .toList();
      expect(toolResults, hasLength(2));
      final byId = {
        for (final m in toolResults)
          m['tool_call_id'] as String: m['content'] as String,
      };
      expect(byId['call-calc'], '= 2');
      expect(
        byId['call-task'],
        contains('Added task #1: Batched task'),
      );
      // The assistant message with both calls precedes the results.
      final assistantIdx = messages.indexWhere(
        (m) =>
            (m as Map<String, dynamic>).containsKey('tool_calls'),
      );
      expect(assistantIdx, greaterThanOrEqualTo(0));
      expect(
        messages.indexWhere(
          (m) =>
              (m as Map<String, dynamic>)['role'] == 'tool',
        ),
        greaterThan(assistantIdx),
      );
    });
  });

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

  group('tracking', () {
    late Directory temp;
    late TimeEntryStore timeStore;
    late FinanceEntryStore financeStore;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_tracking_test');
      timeStore = TimeEntryStore(File('${temp.path}/time_entries.json'));
      financeStore = FinanceEntryStore(
        File('${temp.path}/finance_entries.json'),
      );
    });

    tearDown(() async => temp.delete(recursive: true));

    String today() => JournalStore.dayKey(DateTime.now());

    http.Response finalText(String text) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': text},
          },
        ],
      }),
      200,
    );

    List<String> collectToolResults(Map<String, dynamic> body) {
      final results = <String>[];
      for (final m in body['messages'] as List) {
        if (m is Map<String, dynamic> && m['role'] == 'tool') {
          results.add(m['content'] as String);
        }
      }
      return results;
    }

    test('time tools start, stop and summarize a timer', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-start', 'add_time_entry', {
              'category': 'flutter',
              'tags': ['sky-app'],
            });
          case 2:
            return toolResponse('call-stop', 'stop_time_entry', {});
          case 3:
            return toolResponse('call-sum', 'time_summary', {
              'from': today(),
              'to': today(),
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'track my time'),
      ]);

      expect(reply, 'Done.');
      expect(toolResults, contains('Started timer #1: flutter (running)'));
      expect(
        toolResults.any((r) => r.startsWith('Stopped timer #1: flutter')),
        isTrue,
      );
      expect(
        toolResults.any((r) => r.contains('flutter') && r.contains('Total:')),
        isTrue,
      );

      final entries = await timeStore.loadAll();
      expect(entries.length, 1);
      expect(entries.first.running, isFalse);
      expect(entries.first.tags, ['sky-app']);
    });

    test('finance tools log entries and summarize totals', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-e', 'add_finance_entry', {
              'type': 'expense',
              'amount': 450,
              'category': 'food',
            });
          case 2:
            return toolResponse('call-i', 'add_finance_entry', {
              'type': 'income',
              'amount': 5000,
              'category': 'salary',
            });
          case 3:
            return toolResponse('call-sum', 'finance_summary', {
              'from': today(),
              'to': today(),
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        financeEntries: financeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'log my money'),
      ]);

      expect(reply, 'Done.');
      expect(toolResults, contains('Added expense #1: 450.00 INR (food)'));
      expect(toolResults, contains('Added income #2: 5000.00 INR (salary)'));
      final summary = toolResults.firstWhere((r) => r.contains('net'));
      expect(summary, contains('income 5000.00'));
      expect(summary, contains('expenses 450.00'));
      expect(summary, contains('net +4550.00'));
      expect(summary, contains('- food: 450.00'));
    });

    test('a stop before start comes back as an error string', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        if (round == 1) {
          return toolResponse('call-add', 'add_time_entry', {
            'category': 'flutter',
            'start': '2026-12-23T10:00:00',
            'stop': '2026-12-23T09:00:00',
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'log time'),
      ]);

      expect(reply, 'Okay.');
      expect(toolResults, contains('Error: stop must be after start'));
    });

    test('summary tools pass group_by and filters through', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_time_entry', {
              'category': 'flutter',
              'tags': ['sky-app'],
              'start': '${today()}T09:00:00',
              'stop': '${today()}T10:00:00',
            });
          case 2:
            return toolResponse('call-sum', 'time_summary', {
              'from': today(),
              'to': today(),
              'group_by': 'day',
              'tag': 'sky-app',
            });
          default:
            return finalText('Done.');
        }
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'summarize'),
      ]);

      expect(reply, 'Done.');
      final summary = toolResults.firstWhere((r) => r.contains('Total:'));
      expect(summary, contains('(by day)'));
      expect(summary, contains(today()));
      expect(summary, contains('1h 00m'));
    });

    test('list tools reject a lone from or to', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        toolResults.addAll(collectToolResults(body));
        if (round == 1) {
          return toolResponse('call-list', 'list_time_entries', {
            'from': today(),
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'list'),
      ]);

      expect(reply, 'Okay.');
      expect(
        toolResults,
        contains('Error: from and to must be given together'),
      );
    });
  });

  group('jq', () {
    late Directory temp;
    late TimeEntryStore timeStore;
    late List<List<String>> calls;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_jq_test');
      timeStore = TimeEntryStore(File('${temp.path}/time_entries.json'));
      await timeStore.add(
        start: DateTime(2026, 12, 23, 9),
        stop: DateTime(2026, 12, 23, 10),
        category: 'flutter',
      );
      calls = [];
    });

    tearDown(() async => temp.delete(recursive: true));

    JqRunner fakeJq(
      String stdout, {
      int exitCode = 0,
      String stderr = '',
    }) => JqRunner(
      runner: (executable, arguments) async {
        calls.add([executable, ...arguments]);
        return JqProcessResult(
          exitCode: exitCode,
          stdout: stdout,
          stderr: stderr,
        );
      },
    );

    http.Response finalText(String text) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': text},
          },
        ],
      }),
      200,
    );

    test('jq_query maps the file enum to the real file', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-jq', 'jq_query', {
            'file': 'time_entries',
            'filter': '.entries[] | select(.category == "flutter")',
          });
        }
        return finalText('Done.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
        jq: fakeJq('{"id": 1}\n'),
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'query'),
      ]);

      expect(reply, 'Done.');
      expect(toolResults, contains('{"id": 1}'));
      expect(calls.length, 1);
      expect(calls.first[0], 'jq');
      expect(
        calls.first[1],
        '.entries[] | select(.category == "flutter")',
      );
      expect(calls.first[2], endsWith('time_entries.json'));
    });

    test('jq_query rejects file names outside the sandbox', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-jq', 'jq_query', {
            'file': '../../secrets',
            'filter': '.',
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
        jq: fakeJq('secret'),
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'query'),
      ]);

      expect(reply, 'Okay.');
      expect(
        toolResults.any((r) => r.contains('file must be')),
        isTrue,
      );
      expect(calls, isEmpty); // the runner was never invoked
    });

    test('jq errors come back as error strings', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-jq', 'jq_query', {
            'file': 'time_entries',
            'filter': '???',
          });
        }
        return finalText('Okay.');
      });
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: timeStore,
        jq: fakeJq('', exitCode: 2, stderr: 'jq: error: bad filter'),
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'query'),
      ]);

      expect(reply, 'Okay.');
      expect(toolResults, contains('Error: jq: error: bad filter'));
    });
  });

  test('calculate evaluates expressions exactly', () async {
    var round = 0;
    final toolResults = <String>[];
    final client = MockClient((request) async {
      round++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      for (final m in body['messages'] as List) {
        if (m is Map<String, dynamic> && m['role'] == 'tool') {
          toolResults.add(m['content'] as String);
        }
      }
      if (round == 1) {
        return toolResponse('call-calc', 'calculate', {
          'expression': '(5000 - 570) / 2',
        });
      }
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'Done.'},
            },
          ],
        }),
        200,
      );
    });
    // No stores configured — the calculator is always available.
    final backend = MistralSkyBackend(apiKey: key, client: client);

    final reply = await backend.replyTo([
      msg(1, MessageAuthor.me, 'split it'),
    ]);

    expect(reply, 'Done.');
    expect(toolResults, contains('= 2215'));
  });

  group('goals', () {
    late Directory temp;
    late File goalFile;
    late File timeFile;
    late File financeFile;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_goals_test');
      goalFile = File('${temp.path}/goals.json');
      timeFile = File('${temp.path}/time_entries.json');
      financeFile = File('${temp.path}/finance_entries.json');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    MistralSkyBackend makeBackend(http.Client client) =>
        MistralSkyBackend(
          apiKey: key,
          client: client,
          goals: GoalStore(goalFile),
          timeEntries: TimeEntryStore(timeFile),
          financeEntries: FinanceEntryStore(financeFile),
        );

    test('add_goal and list_goals drive the goal list', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        switch (round) {
          case 1:
            return toolResponse('call-add', 'add_goal', {
              'title': 'Food budget',
              'kind': 'spending_limit',
              'category': 'food',
              'period': 'month',
              'target': 10000,
            });
          case 2:
            return toolResponse('call-list', 'list_goals', {});
          default:
            return http.Response(
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'role': 'assistant',
                      'content': 'Goal set.',
                    },
                  },
                ],
              }),
              200,
            );
        }
      });

      final reply = await makeBackend(client).replyTo([
        msg(1, MessageAuthor.me, 'budget 10k for food this month'),
      ]);

      expect(reply, 'Goal set.');
      expect(toolResults, contains('Added goal #1: Food budget'));
      expect(
        toolResults.any((r) => r.contains('#1 Food budget')),
        isTrue,
      );
      final goals = await GoalStore(goalFile).loadAll();
      expect(goals.length, 1);
      expect(goals.first.kind, 'spending_limit');
      expect(goals.first.target, 10000);
    });

    test('check_goals computes progress from the tracked data', () async {
      // Seed: 9,500 ₹ of food expenses this month against a 10,000 ₹
      // limit → WARNING (95%).
      final finance = FinanceEntryStore(financeFile);
      await finance.add(
        type: 'expense',
        amount: 9500,
        category: 'food',
        date: DateTime.now(),
      );
      final goals = GoalStore(goalFile);
      await goals.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );

      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-check', 'check_goals', {});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'Careful with food spending.',
                },
              },
            ],
          }),
          200,
        );
      });

      final reply = await makeBackend(client).replyTo([
        msg(1, MessageAuthor.me, 'how am I doing on my goals?'),
      ]);

      expect(reply, 'Careful with food spending.');
      final checked = toolResults.firstWhere(
        (r) => r.contains('Food budget'),
      );
      expect(checked, contains('₹9500 of ₹10000 (95%)'));
      expect(checked, contains('WARNING'));
    });

    test('delete_goal is confirmation-gated', () async {
      final goals = GoalStore(goalFile);
      await goals.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );

      var round = 0;
      late List capturedMessages;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        capturedMessages = body['messages'] as List;
        if (round == 1 || round == 3) {
          return toolResponse('call-del', 'delete_goal', {'id': 1});
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': round == 2
                      ? 'Should I delete the goal? This cannot be undone.'
                      : 'Deleted.',
                },
              },
            ],
          }),
          200,
        );
      });
      final backend = makeBackend(client);

      // Run 1: blocked, she asks.
      final ask = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete my food goal'),
      ]);
      expect(ask, contains('Should I delete'));
      expect((await goals.loadAll()).length, 1); // NOT deleted
      final blocked = capturedMessages.last as Map<String, dynamic>;
      expect(blocked['role'], 'tool');
      expect(blocked['content'], contains('BLOCKED'));

      // Run 2: user confirms — now it executes.
      final done = await backend.replyTo([
        msg(1, MessageAuthor.me, 'delete my food goal'),
        msg(2, MessageAuthor.sky, ask),
        msg(3, MessageAuthor.me, 'yes'),
      ]);
      expect(done, 'Deleted.');
      expect(await goals.loadAll(), isEmpty);
    });

    test('system prompt describes goals and her agents.md manual',
        () async {
      late String systemPrompt;
      final memoryDir =
          await Directory.systemTemp.createTemp('backend_goals_prompt');
      final client = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        systemPrompt =
            (body['messages'] as List)[0]['content'] as String;
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'hi',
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
        memory: MemoryStore(memoryDir),
        goals: GoalStore(goalFile),
        timeEntries: TimeEntryStore(timeFile),
        financeEntries: FinanceEntryStore(financeFile),
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'hi')]);

      expect(systemPrompt, contains('Goals & budgets'));
      expect(systemPrompt, contains('check_goals'));
      expect(systemPrompt, contains('agents.md is different'));
      expect(systemPrompt, contains('delete_goal'));
      await memoryDir.delete(recursive: true);
    });
  });

  group('reports', () {
    late Directory temp;
    late Directory reportsDir;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_reports_test');
      reportsDir = Directory('${temp.path}/reports');
    });

    tearDown(() async {
      await temp.delete(recursive: true);
    });

    test('write_report_file writes a sanitized file and returns the marker',
        () async {
      var round = 0;
      final toolResults = <String>[];
      late String systemPrompt;
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (round == 1) {
          systemPrompt =
              (body['messages'] as List)[0]['content'] as String;
        }
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-report', 'write_report_file', {
            'filename': 'december-money.html',
            'html': '<html><body onload="evil()">'
                '<script>alert(1)</script>'
                '<h1>Report</h1></body></html>',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'here you go [[report:december-money.html]]',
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
        reports: ReportStore(reportsDir),
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'send me an html report'),
      ]);

      expect(reply, contains('[[report:december-money.html]]'));
      final result = toolResults.firstWhere((r) => r.contains('Wrote'));
      expect(result, contains('reports/december-money.html'));
      expect(result, contains('[[report:december-money.html]]'));
      // The file exists on disk, sanitized.
      final file = File('${reportsDir.path}/december-money.html');
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();
      expect(content.contains('<script'), isFalse);
      expect(content.contains('onload'), isFalse);
      expect(content, contains('<h1>Report</h1>'));
      // The prompt teaches the marker convention and the report style.
      expect(systemPrompt, contains('HTML reports'));
      expect(systemPrompt, contains('[[report:filename.html]]'));
      expect(systemPrompt, contains('minimalist'));
      expect(systemPrompt, contains('JetBrains Mono'));
      expect(systemPrompt, contains('inline SVG'));
    });

    test('write_report_file validates its arguments', () async {
      var round = 0;
      final toolResults = <String>[];
      final client = MockClient((request) async {
        round++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        for (final m in body['messages'] as List) {
          if (m is Map<String, dynamic> && m['role'] == 'tool') {
            toolResults.add(m['content'] as String);
          }
        }
        if (round == 1) {
          return toolResponse('call-bad', 'write_report_file', {
            'filename': '',
            'html': '<p>x</p>',
          });
        }
        return http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {
                  'role': 'assistant',
                  'content': 'ok',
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
        reports: ReportStore(reportsDir),
      );

      await backend.replyTo([msg(1, MessageAuthor.me, 'report')]);

      expect(toolResults, contains('Error: filename is required'));
    });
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
