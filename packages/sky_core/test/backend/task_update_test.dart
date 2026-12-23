import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('task updates', () {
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
}
