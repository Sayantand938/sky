import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('task listing', () {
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

  });
}
