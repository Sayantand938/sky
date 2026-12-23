import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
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

  });
}
