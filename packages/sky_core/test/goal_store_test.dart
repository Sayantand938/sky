import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';


void main() {
  late Directory temp;
  late File goalFile;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('goal_store_test');
    goalFile = File('${temp.path}/goals.json');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  group('store', () {
    test('add, loadAll, delete with persistent id counter', () async {
      final store = GoalStore(goalFile);
      expect(await store.loadAll(), isEmpty);

      final g1 = await store.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );
      final g2 = await store.add(
        title: 'Flutter hours',
        kind: 'time_target',
        category: 'flutter',
        period: 'week',
        target: 10,
      );
      expect(g1.id, 1);
      expect(g2.id, 2);

      // Persisted as JSON and reloaded.
      final reloaded = GoalStore(goalFile);
      final all = await reloaded.loadAll();
      expect(all.length, 2);
      expect(all[0].title, 'Food budget');
      expect(all[0].target, 10000);
      expect(all[1].kind, 'time_target');

      // Ids are never reused after a delete.
      expect(await reloaded.delete(1), isTrue);
      expect(await reloaded.delete(99), isFalse);
      final g3 = await reloaded.add(
        title: 'Third',
        kind: 'spending_limit',
        category: 'fun',
        period: 'week',
        target: 500,
      );
      expect(g3.id, 3);
      expect((await reloaded.loadAll()).map((g) => g.id), [2, 3]);
    });

    test('add validates kind, period, target and category', () async {
      final store = GoalStore(goalFile);
      await expectLater(
        store.add(
          title: 'x',
          kind: 'bad',
          category: 'food',
          period: 'month',
          target: 1,
        ),
        throwsArgumentError,
      );
      await expectLater(
        store.add(
          title: 'x',
          kind: 'spending_limit',
          category: 'food',
          period: 'year',
          target: 1,
        ),
        throwsArgumentError,
      );
      await expectLater(
        store.add(
          title: 'x',
          kind: 'spending_limit',
          category: 'food',
          period: 'month',
          target: 0,
        ),
        throwsArgumentError,
      );
      await expectLater(
        store.add(
          title: 'x',
          kind: 'spending_limit',
          category: ' ',
          period: 'month',
          target: 1,
        ),
        throwsArgumentError,
      );
    });
  });
  group('update', () {
    test('edits fields in place', () async {
      final store = GoalStore(goalFile);
      final goal = await store.add(
        title: 'Food budget',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 10000,
      );
      final ok = await store.update(
        goal.id,
        title: 'Food',
        target: 15000,
      );
      expect(ok, isTrue);

      final loaded = (await store.loadAll()).single;
      expect(loaded.title, 'Food');
      expect(loaded.target, 15000);
      expect(loaded.kind, 'spending_limit'); // untouched
      expect(loaded.period, 'month');
    });

    test('validates kind, period, target, category; false for unknown id', () async {
      final store = GoalStore(goalFile);
      final goal = await store.add(
        title: 'g',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 100,
      );
      await expectLater(
        store.update(goal.id, kind: 'nope'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(goal.id, period: 'year'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(goal.id, target: 0),
        throwsArgumentError,
      );
      await expectLater(
        store.update(goal.id, category: ' '),
        throwsArgumentError,
      );
      expect(await store.update(99, target: 5), isFalse);
    });
  });
}
