import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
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

  /// Wednesday 2026-12-23, noon local — week = Mon 21st → Sun 27th,
  /// month = Dec 1st → Dec 31st.
  final now = DateTime(2026, 12, 23, 12);

  FinanceEntry expense(
    int id,
    double amount,
    String category,
    DateTime date,
  ) =>
      FinanceEntry(
        id: id,
        type: 'expense',
        amount: amount,
        currency: 'INR',
        category: category,
        date: date,
        note: null,
        createdAt: date,
        updatedAt: date,
      );

  TimeEntry time(
    int id,
    String category,
    DateTime start,
    DateTime? stop,
  ) =>
      TimeEntry(
        id: id,
        start: start,
        stop: stop,
        category: category,
        tags: const [],
        note: null,
        createdAt: start,
        updatedAt: start,
      );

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

  group('computeStatus — spending_limit', () {
    test('on_track below 80%, warning at 80-100%, exceeded over', () {
      final goal = Goal(
        id: 1,
        title: 'Food',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 1000,
        createdAt: now,
      );

      String stateFor(double spent) => GoalStore.computeStatus(
            goal,
            timeEntries: const [],
            financeEntries: [
              expense(1, spent, 'food', DateTime(2026, 12, 10)),
            ],
            now: now,
          ).state;

      expect(stateFor(500), 'on_track'); // 50%
      expect(stateFor(799), 'on_track'); // 79.9%
      expect(stateFor(800), 'warning'); // exactly 80%
      expect(stateFor(1000), 'warning'); // exactly 100%
      expect(stateFor(1001), 'exceeded');
    });

    test('ignores income, other categories and out-of-period entries',
        () {
      final goal = Goal(
        id: 1,
        title: 'Food',
        kind: 'spending_limit',
        category: 'food',
        period: 'month',
        target: 1000,
        createdAt: now,
      );
      final status = GoalStore.computeStatus(
        goal,
        timeEntries: const [],
        financeEntries: [
          expense(1, 600, 'food', DateTime(2026, 12, 10)),
          expense(2, 500, 'transport', DateTime(2026, 12, 10)),
          FinanceEntry(
            id: 3,
            type: 'income',
            amount: 9000,
            currency: 'INR',
            category: 'food',
            date: DateTime(2026, 12, 10),
            note: null,
            createdAt: now,
            updatedAt: now,
          ),
          expense(4, 700, 'food', DateTime(2026, 11, 30)), // last month
          expense(5, 700, 'food', DateTime(2027, 1, 1)), // next month
        ],
        now: now,
      );
      expect(status.current, 600);
      expect(status.state, 'on_track');
      expect(status.unit, 'INR');
      expect(status.percentUsed, 60);
      expect(Periods.dayKey(status.periodStart), '2026-12-01');
      expect(Periods.dayKey(status.periodEnd), '2026-12-31');
    });

    test('week period runs Monday to Sunday', () {
      final goal = Goal(
        id: 1,
        title: 'Fun',
        kind: 'spending_limit',
        category: 'fun',
        period: 'week',
        target: 1000,
        createdAt: now,
      );
      final status = GoalStore.computeStatus(
        goal,
        timeEntries: const [],
        financeEntries: [
          expense(1, 400, 'fun', DateTime(2026, 12, 21)), // Monday
          expense(2, 400, 'fun', DateTime(2026, 12, 27)), // Sunday
          expense(3, 900, 'fun', DateTime(2026, 12, 20)), // prev Sunday
        ],
        now: now,
      );
      expect(status.current, 800);
      expect(status.state, 'warning');
      expect(Periods.dayKey(status.periodStart), '2026-12-21');
      expect(Periods.dayKey(status.periodEnd), '2026-12-27');
    });

    test('category matching is case-insensitive', () {
      final goal = Goal(
        id: 1,
        title: 'Food',
        kind: 'spending_limit',
        category: 'Food',
        period: 'month',
        target: 1000,
        createdAt: now,
      );
      final status = GoalStore.computeStatus(
        goal,
        timeEntries: const [],
        financeEntries: [
          expense(1, 900, 'food', DateTime(2026, 12, 10)),
        ],
        now: now,
      );
      expect(status.current, 900);
      expect(status.state, 'warning');
    });
  });

  group('computeStatus — time_target', () {
    Goal timeGoal(double target) => Goal(
          id: 1,
          title: 'Flutter',
          kind: 'time_target',
          category: 'flutter',
          period: 'week',
          target: target,
          createdAt: now,
        );

    test('met when the target is reached', () {
      final status = GoalStore.computeStatus(
        timeGoal(4),
        timeEntries: [
          time(1, 'flutter', DateTime(2026, 12, 21, 9),
              DateTime(2026, 12, 21, 11)), // 2h Monday
          time(2, 'flutter', DateTime(2026, 12, 22, 9),
              DateTime(2026, 12, 22, 11)), // 2h Tuesday
        ],
        financeEntries: const [],
        now: now,
      );
      expect(status.current, 4);
      expect(status.state, 'met');
      expect(status.unit, 'hours');
    });

    test('on_track when pace is ahead of the elapsed fraction', () {
      // Wed noon: 2.5 of 7 days elapsed (~36%). 4h of a 10h target
      // is 40% — ahead of pace.
      final status = GoalStore.computeStatus(
        timeGoal(10),
        timeEntries: [
          time(1, 'flutter', DateTime(2026, 12, 21, 9),
              DateTime(2026, 12, 21, 13)), // 4h
        ],
        financeEntries: const [],
        now: now,
      );
      expect(status.current, 4);
      expect(status.state, 'on_track');
    });

    test('behind when pace lags the elapsed fraction', () {
      // 1h of a 10h target (10%) vs ~36% of the week elapsed.
      final status = GoalStore.computeStatus(
        timeGoal(10),
        timeEntries: [
          time(1, 'flutter', DateTime(2026, 12, 21, 9),
              DateTime(2026, 12, 21, 10)), // 1h
        ],
        financeEntries: const [],
        now: now,
      );
      expect(status.current, 1);
      expect(status.state, 'behind');
    });

    test('running timers count up to now, clamped to the period end',
        () {
      final status = GoalStore.computeStatus(
        timeGoal(10),
        timeEntries: [
          // Running since Wednesday 10:00 — 2h by noon.
          time(1, 'flutter', DateTime(2026, 12, 23, 10), null),
          // Started last week — outside the period, ignored.
          time(2, 'flutter', DateTime(2026, 12, 20, 9),
              DateTime(2026, 12, 20, 17)),
          // Other category — ignored.
          time(3, 'work', DateTime(2026, 12, 23, 9),
              DateTime(2026, 12, 23, 12)),
        ],
        financeEntries: const [],
        now: now,
      );
      expect(status.current, 2);
      expect(status.state, 'behind');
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
