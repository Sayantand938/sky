import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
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
}
