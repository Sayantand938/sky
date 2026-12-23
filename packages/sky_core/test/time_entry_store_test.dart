import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late File file;
  late TimeEntryStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('time_entry_store_test');
    file = File('${temp.path}/time_entries.json');
    store = TimeEntryStore(file);
  });

  tearDown(() async => temp.delete(recursive: true));

  final start = DateTime(2026, 12, 23, 9);
  final stop = DateTime(2026, 12, 23, 10, 30);

  test('add persists entries with incrementing ids', () async {
    final first = await store.add(
      start: start,
      stop: stop,
      category: 'flutter',
      tags: ['sky-app'],
      note: 'ui work',
    );
    final second = await store.add(start: start, category: 'errands');

    expect(first.id, 1);
    expect(second.id, 2);
    expect(second.running, isTrue);

    final loaded = await TimeEntryStore(file).loadAll();
    expect(loaded.length, 2);
    expect(loaded[0].category, 'flutter');
    expect(loaded[0].tags, ['sky-app']);
    expect(loaded[0].note, 'ui work');
    expect(loaded[0].duration(), const Duration(hours: 1, minutes: 30));
    expect(loaded[0].createdAt, isNotNull);
    expect(loaded[0].updatedAt, isNotNull);
  });

  test('validation: category required, stop after start', () async {
    await expectLater(
      store.add(start: start, category: ' '),
      throwsArgumentError,
    );
    await expectLater(
      store.add(start: stop, stop: start, category: 'x'),
      throwsArgumentError,
    );
  });

  test('stop finishes the latest running entry, or one by id', () async {
    await store.add(start: start, category: 'a');
    await store.add(start: start, category: 'b');

    final stopped = await store.stop(at: stop);
    expect(stopped, isNotNull);
    expect(stopped!.category, 'b');
    expect(stopped.running, isFalse);
    expect(stopped.duration(), const Duration(hours: 1, minutes: 30));

    final byId = await store.stop(id: 1, at: stop);
    expect(byId!.category, 'a');
    expect(await store.stop(at: stop), isNull); // nothing running
  });

  test('stop on a missing or finished entry returns null', () async {
    await store.add(start: start, stop: stop, category: 'a');
    expect(await store.stop(id: 1, at: stop), isNull);
    expect(await store.stop(id: 99, at: stop), isNull);
  });

  test('stop before start throws', () async {
    await store.add(start: stop, category: 'a');
    await expectLater(store.stop(at: start), throwsArgumentError);
  });

  test('delete removes an entry', () async {
    await store.add(start: start, category: 'a');
    await store.add(start: start, category: 'b');
    expect(await store.delete(1), isTrue);
    expect(await store.delete(1), isFalse);
    expect((await store.loadAll()).map((e) => e.id), [2]);
  });

  test('summary groups durations by category within the range', () async {
    await store.add(
      start: DateTime(2026, 12, 20, 9),
      stop: DateTime(2026, 12, 20, 10),
      category: 'flutter',
    );
    await store.add(
      start: DateTime(2026, 12, 21, 9),
      stop: DateTime(2026, 12, 21, 11),
      category: 'flutter',
    );
    await store.add(
      start: DateTime(2026, 12, 21, 12),
      stop: DateTime(2026, 12, 21, 12, 30),
      category: 'errands',
    );
    await store.add(
      start: DateTime(2026, 12, 25, 9),
      stop: DateTime(2026, 12, 25, 10),
      category: 'outside',
    );

    final s = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 23),
    );
    expect(s.byGroup['flutter'], const Duration(hours: 3));
    expect(s.byGroup['errands'], const Duration(minutes: 30));
    expect(s.total, const Duration(hours: 3, minutes: 30));
    expect(s.entryCount, 3);
    expect(s.runningCount, 0);
    expect(s.byGroup.containsKey('outside'), isFalse);
  });

  test('summary counts running entries up to now', () async {
    await store.add(start: DateTime(2026, 12, 23, 9), category: 'flutter');
    final s = await store.summary(
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 23),
      now: DateTime(2026, 12, 23, 10),
    );
    expect(s.total, const Duration(hours: 1));
    expect(s.runningCount, 1);
  });

  test('summary groups by day, week and month', () async {
    await store.add(
      start: DateTime(2026, 12, 21, 9),
      stop: DateTime(2026, 12, 21, 10),
      category: 'flutter',
    );
    await store.add(
      start: DateTime(2026, 12, 23, 9),
      stop: DateTime(2026, 12, 23, 11),
      category: 'flutter',
    );
    await store.add(
      start: DateTime(2026, 12, 23, 12),
      stop: DateTime(2026, 12, 23, 13),
      category: 'errands',
    );

    final byDay = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      groupBy: 'day',
    );
    expect(byDay.byGroup['2026-12-21'], const Duration(hours: 1));
    expect(byDay.byGroup['2026-12-23'], const Duration(hours: 3));

    // Both days fall in the week starting Monday 2026-12-21.
    final byWeek = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      groupBy: 'week',
    );
    expect(byWeek.byGroup, {
      'week of 2026-12-21': const Duration(hours: 4),
    });

    final byMonth = await store.summary(
      DateTime(2026, 12, 20),
      DateTime(2026, 12, 31),
      groupBy: 'month',
    );
    expect(byMonth.byGroup, {'2026-12': const Duration(hours: 4)});
  });

  test('summary filters by category and tag', () async {
    await store.add(
      start: DateTime(2026, 12, 23, 9),
      stop: DateTime(2026, 12, 23, 10),
      category: 'flutter',
      tags: ['sky-app'],
    );
    await store.add(
      start: DateTime(2026, 12, 23, 9),
      stop: DateTime(2026, 12, 23, 10),
      category: 'errands',
    );

    final byCategory = await store.summary(
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 23),
      category: 'flutter',
    );
    expect(byCategory.total, const Duration(hours: 1));
    expect(byCategory.entryCount, 1);

    final byTag = await store.summary(
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 23),
      tag: 'sky-app',
    );
    expect(byTag.total, const Duration(hours: 1));

    final noMatch = await store.summary(
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 23),
      tag: 'nope',
    );
    expect(noMatch.entryCount, 0);
  });

  test('summary rejects an unknown group_by', () async {
    await expectLater(
      store.summary(
        DateTime(2026, 12, 23),
        DateTime(2026, 12, 23),
        groupBy: 'year',
      ),
      throwsArgumentError,
    );
  });

  test('query filters by day, range, category and tag', () async {
    await store.add(
      start: DateTime(2026, 12, 21, 9),
      stop: DateTime(2026, 12, 21, 10),
      category: 'flutter',
      tags: ['sky-app'],
    );
    await store.add(
      start: DateTime(2026, 12, 23, 9),
      stop: DateTime(2026, 12, 23, 10),
      category: 'errands',
    );

    expect(
      (await store.query(date: DateTime(2026, 12, 21)))
          .map((e) => e.category),
      ['flutter'],
    );
    expect(
      (await store.query(
        from: DateTime(2026, 12, 22),
        to: DateTime(2026, 12, 31),
      ))
          .map((e) => e.category),
      ['errands'],
    );
    expect((await store.query(category: 'flutter')).length, 1);
    expect((await store.query(tag: 'sky-app')).length, 1);
    expect((await store.query()).length, 2);
  });

  test('formatDuration renders compact spans', () {
    expect(
      TimeEntryStore.formatDuration(const Duration(hours: 1, minutes: 5)),
      '1h 05m',
    );
    expect(
      TimeEntryStore.formatDuration(
        const Duration(minutes: 45, seconds: 30),
      ),
      '45m 30s',
    );
    expect(
      TimeEntryStore.formatDuration(const Duration(seconds: 12)),
      '12s',
    );
  });

  group('update', () {
    test('edits fields in place; empty note clears; updatedAt bumps', () async {
      final entry = await store.add(
        start: start,
        stop: stop,
        category: 'flutter',
        tags: ['sky-app'],
        note: 'ui work',
      );
      final ok = await store.update(
        entry.id,
        category: 'sky',
        tags: ['coding'],
        note: '',
      );
      expect(ok, isTrue);

      final loaded = (await store.loadAll()).single;
      expect(loaded.category, 'sky');
      expect(loaded.tags, ['coding']);
      expect(loaded.note, isNull);
      expect(loaded.start, start); // untouched fields stay
      expect(loaded.stop, stop);
      expect(loaded.updatedAt.isAfter(entry.updatedAt), isTrue);
    });

    test('validates stop-after-start against the new values', () async {
      final entry = await store.add(
        start: start,
        stop: stop,
        category: 'x',
      );
      // Moving start past the existing stop is rejected.
      await expectLater(
        store.update(entry.id, start: DateTime(2026, 12, 23, 11)),
        throwsArgumentError,
      );
      // Moving both together works.
      expect(
        await store.update(
          entry.id,
          start: DateTime(2026, 12, 23, 8),
          stop: DateTime(2026, 12, 23, 12),
        ),
        isTrue,
      );
      final loaded = (await store.loadAll()).single;
      expect(loaded.start, DateTime(2026, 12, 23, 8));
      expect(loaded.stop, DateTime(2026, 12, 23, 12));
    });

    test('false for unknown id; rejects empty category', () async {
      expect(await store.update(99, category: 'x'), isFalse);
      final entry = await store.add(start: start, category: 'x');
      await expectLater(
        store.update(entry.id, category: ' '),
        throwsArgumentError,
      );
    });
  });
}
