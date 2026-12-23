import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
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
}
