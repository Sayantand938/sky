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
