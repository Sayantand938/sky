import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
  group('journal search', () {
    late Directory temp;
    late JournalStore store;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('backend_journal_test');
      store = JournalStore(Directory('${temp.path}/journal'));
    });

    tearDown(() async {
      await temp.delete(recursive: true);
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
}
