import 'dart:io';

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
}
