import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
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
}
