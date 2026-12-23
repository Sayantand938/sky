import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import '../helpers/backend_harness.dart';

void main() {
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

  });
}
