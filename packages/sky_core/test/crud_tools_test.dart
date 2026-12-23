import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

/// End-to-end tests for the JSON-record CRUD tools (update/delete
/// across time, finance, journal and goals) — the model asks for the
/// tool, the backend executes it against a real store on disk.
///
/// Markdown memory files already have full CRUD (save / read /
/// patch / delete) covered in mistral_sky_backend_test.dart.

void main() {
  const key = 'test-key';

  ChatMessage msg(int id, MessageAuthor author, String text) => ChatMessage(
    id: id,
    author: author,
    text: text,
    sentAt: DateTime.utc(2026, 1, 1),
  );

  http.Response toolResponse(
    String id,
    String name,
    Map<String, Object?> args,
  ) =>
      http.Response(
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

  http.Response textResponse(String text) => http.Response(
    jsonEncode({
      'choices': [
        {
          'message': {'role': 'assistant', 'content': text},
        },
      ],
    }),
    200,
  );

  /// A client that makes [tool] on round 1, then replies [reply].
  /// Returns the client and a getter for the captured tool-result
  /// message sent back to the model on round 2.
  (MockClient, List<dynamic> Function()) toolClient(
    String toolName,
    Map<String, Object?> args,
    String reply,
  ) {
    var round = 0;
    late List<dynamic> captured;
    final client = MockClient((request) async {
      round++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      captured = body['messages'] as List<dynamic>;
      if (round == 1) return toolResponse('call1', toolName, args);
      return textResponse(reply);
    });
    return (client, () => captured);
  }

  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('crud_tools_test');
  });

  tearDown(() async => temp.delete(recursive: true));

  group('update_time_entry', () {
    test('edits the entry on disk and reports back to the model', () async {
      final store = TimeEntryStore(File('${temp.path}/time_entries.json'));
      final entry = await store.add(
        start: DateTime(2026, 12, 23, 9),
        stop: DateTime(2026, 12, 23, 10),
        category: 'flutter',
      );
      final (client, captured) = toolClient(
        'update_time_entry',
        {'id': entry.id, 'category': 'sky', 'note': 'fixed'},
        'Fixed it.',
      );
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: store,
        confirmationRequired: false,
      );

      final reply = await backend.replyTo([
        msg(1, MessageAuthor.me, 'that was sky not flutter'),
      ]);

      expect(reply, 'Fixed it.');
      final loaded = (await store.loadAll()).single;
      expect(loaded.category, 'sky');
      expect(loaded.note, 'fixed');
      final toolMessage = captured().last as Map<String, dynamic>;
      expect(toolMessage['role'], 'tool');
      expect(toolMessage['content'], 'Updated time entry #${entry.id}');
    });

    test('unknown id surfaces a readable error', () async {
      final store = TimeEntryStore(File('${temp.path}/time_entries.json'));
      final (client, captured) = toolClient(
        'update_time_entry',
        {'id': 99, 'category': 'x'},
        'hmm',
      );
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        timeEntries: store,
        confirmationRequired: false,
      );
      await backend.replyTo([msg(1, MessageAuthor.me, 'fix entry 99')]);
      final toolMessage = captured().last as Map<String, dynamic>;
      expect(toolMessage['content'], 'Error: no time entry #99');
    });
  });

  group('update_finance_entry', () {
    test('edits the amount on disk', () async {
      final store = FinanceEntryStore(
        File('${temp.path}/finance_entries.json'),
      );
      final entry = await store.add(
        type: 'expense',
        amount: 100,
        category: 'food',
      );
      final (client, captured) = toolClient(
        'update_finance_entry',
        {'id': entry.id, 'amount': 250},
        'Corrected to 250.',
      );
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        financeEntries: store,
        confirmationRequired: false,
      );

      await backend.replyTo([
        msg(1, MessageAuthor.me, 'it was 250 not 100'),
      ]);

      final loaded = (await store.loadAll()).single;
      expect(loaded.amount, 250);
      final toolMessage = captured().last as Map<String, dynamic>;
      expect(
        toolMessage['content'],
        'Updated finance entry #${entry.id}',
      );
    });
  });

  group('journal update + delete', () {
    test('update_journal_entry edits text and tags on disk', () async {
      final store = JournalStore(Directory('${temp.path}/journal'));
      final entry = await store.addEntry(
        DateTime(2026, 12, 23),
        'me',
        'ate biriyani',
      );
      final (client, captured) = toolClient(
        'update_journal_entry',
        {
          'id': entry.id,
          'text': 'ate biriyani at the marriage function',
          'tags': ['marriage', 'food'],
        },
        'Noted properly.',
      );
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        journal: store,
        confirmationRequired: false,
      );

      await backend.replyTo([
        msg(1, MessageAuthor.me, 'add more detail to that entry'),
      ]);

      final loaded = (await store.loadAll()).single;
      expect(loaded.text, 'ate biriyani at the marriage function');
      expect(loaded.tags, ['marriage', 'food']);
      final toolMessage = captured().last as Map<String, dynamic>;
      expect(
        toolMessage['content'],
        'Updated journal entry #${entry.id}',
      );
    });

    test(
      'delete_journal_entry is confirmation-gated, then deletes',
      () async {
        final store = JournalStore(Directory('${temp.path}/journal'));
        final entry = await store.addEntry(
          DateTime(2026, 12, 23),
          'me',
          'mistake',
        );
        var round = 0;
        late List<dynamic> captured;
        final client = MockClient((request) async {
          round++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          captured = body['messages'] as List<dynamic>;
          if (round == 1 || round == 3) {
            // Both runs: the model attempts the delete.
            return toolResponse('call1', 'delete_journal_entry', {
              'id': entry.id,
            });
          }
          return textResponse(
            round == 2
                ? 'Should I delete that journal entry? This cannot be undone.'
                : 'Deleted.',
          );
        });
        final backend = MistralSkyBackend(
          apiKey: key,
          client: client,
          journal: store,
        );

        // Round 1: the model asks to delete; the gate blocks it.
        final ask = await backend.replyTo([
          msg(1, MessageAuthor.me, 'delete that journal entry'),
        ]);
        expect(ask, contains('Should I delete'));
        expect((await store.loadAll()), hasLength(1)); // not deleted

        // Round 2: the user confirms in the thread.
        final done = await backend.replyTo([
          msg(1, MessageAuthor.me, 'delete that journal entry'),
          msg(2, MessageAuthor.sky, ask),
          msg(3, MessageAuthor.me, 'yes'),
        ]);
        expect(done, 'Deleted.');
        expect(await store.loadAll(), isEmpty);
        final toolMessage = captured.last as Map<String, dynamic>;
        expect(toolMessage['role'], 'tool');
        expect(
          toolMessage['content'],
          'Deleted journal entry #${entry.id}',
        );
      },
    );
  });

  group('update_goal', () {
    test('edits the target on disk', () async {
      final store = GoalStore(File('${temp.path}/goals.json'));
      final goal = await store.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );
      final (client, captured) = toolClient(
        'update_goal',
        {'id': goal.id, 'target': 15000},
        'Budget raised.',
      );
      final backend = MistralSkyBackend(
        apiKey: key,
        client: client,
        goals: store,
        confirmationRequired: false,
      );

      await backend.replyTo([
        msg(1, MessageAuthor.me, 'raise my food budget to 15000'),
      ]);

      final loaded = (await store.loadAll()).single;
      expect(loaded.target, 15000);
      final toolMessage = captured().last as Map<String, dynamic>;
      expect(toolMessage['content'], 'Updated goal #${goal.id}');
    });
  });
}
