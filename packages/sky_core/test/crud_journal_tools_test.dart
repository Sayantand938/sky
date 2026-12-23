import 'dart:convert';
import 'dart:io';

import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

/// End-to-end tests for the JSON-record CRUD tools (update/delete
/// across time, finance, journal and goals) — the model asks for the
/// tool, the backend executes it against a real store on disk.
///
/// Markdown memory files already have full CRUD (save / read /
/// patch / delete) covered in backend/memory_tools_test.dart.

import 'helpers/backend_harness.dart';
import 'helpers/crud_harness.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('crud_tools_test');
  });

  tearDown(() async => temp.delete(recursive: true));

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
}
