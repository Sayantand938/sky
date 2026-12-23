import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late File file;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('task_store_test');
    file = File('${temp.path}/tasks.json');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('add assigns incrementing ids and persists', () async {
    final store = TaskStore(file);
    final first = await store.add('Buy groceries');
    final second = await store.add('Call the dentist\nand bring the card');

    expect(first.id, 1);
    expect(second.id, 2);
    expect(second.title, 'Call the dentist'); // one line only

    // A fresh instance reads the persisted file.
    final tasks = await TaskStore(file).loadAll();
    expect(tasks.map((t) => t.title), [
      'Buy groceries',
      'Call the dentist',
    ]);
    expect(tasks.every((t) => !t.done), isTrue);
    expect(tasks.every((t) => t.priority == 'medium'), isTrue);
    expect(tasks.every((t) => t.due == null), isTrue);
  });

  test('add stores due date, priority and note as JSON', () async {
    final store = TaskStore(file);
    await store.add(
      'Finish report',
      due: '2026-12-24',
      priority: 'high',
      note: 'Send to Priya first',
    );

    final raw =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    final entry = (raw['entries'] as List).first as Map<String, dynamic>;
    expect(entry['due'], '2026-12-24');
    expect(entry['priority'], 'high');
    expect(entry['note'], 'Send to Priya first');
    expect(entry['done'], false);
    expect(raw['nextId'], 2);

    final task = (await store.loadAll()).single;
    expect(task.due, '2026-12-24');
    expect(task.priority, 'high');
    expect(task.note, 'Send to Priya first');
  });

  test('add rejects a malformed due date and bad priority', () async {
    final store = TaskStore(file);
    await expectLater(
      store.add('x', due: 'tomorrow'),
      throwsArgumentError,
    );
    await expectLater(
      store.add('x', due: '2026-02-31'),
      throwsArgumentError,
    );
    await expectLater(
      store.add('x', priority: 'urgent'),
      throwsArgumentError,
    );
  });

  test('loadAll on a missing file returns empty', () async {
    expect(await TaskStore(file).loadAll(), isEmpty);
  });

  test('complete marks a task done and persists', () async {
    final store = TaskStore(file);
    await store.add('Buy groceries');
    await store.add('Call the dentist');

    expect(await store.complete(1), isTrue);
    expect(await store.complete(99), isFalse);

    final tasks = await store.loadAll();
    expect(tasks[0].done, isTrue);
    expect(tasks[1].done, isFalse);
  });

  test('delete removes a task', () async {
    final store = TaskStore(file);
    await store.add('Buy groceries');
    await store.add('Call the dentist');

    expect(await store.delete(1), isTrue);
    expect(await store.delete(1), isFalse);

    final tasks = await store.loadAll();
    expect(tasks.map((t) => t.id), [2]);
  });

  test('ids are never reused after deletes', () async {
    final store = TaskStore(file);
    await store.add('a');
    await store.add('b');
    await store.delete(2);

    final third = await store.add('c');
    expect(third.id, 3);
  });

  test('update reschedules, reprioritizes and edits', () async {
    final store = TaskStore(file);
    await store.add(
      'Dentist',
      due: '2026-12-20',
      priority: 'low',
      note: 'Bring card',
    );

    expect(
      await store.update(
        1,
        due: '2026-12-27',
        priority: 'high',
        note: 'Bring card and insurance',
      ),
      isTrue,
    );
    final task = (await store.loadAll()).single;
    expect(task.due, '2026-12-27');
    expect(task.priority, 'high');
    expect(task.note, 'Bring card and insurance');
    expect(task.title, 'Dentist'); // untouched

    expect(await store.update(99, title: 'x'), isFalse);
  });

  test('update clears due and note with an empty string', () async {
    final store = TaskStore(file);
    await store.add('Dentist', due: '2026-12-20', note: 'Bring card');

    await store.update(1, due: '', note: '');
    final task = (await store.loadAll()).single;
    expect(task.due, isNull);
    expect(task.note, isNull);
  });

  test('update rejects a malformed due date and bad priority',
      () async {
    final store = TaskStore(file);
    await store.add('Dentist');
    await expectLater(
      store.update(1, due: 'next week'),
      throwsArgumentError,
    );
    await expectLater(
      store.update(1, priority: 'urgent'),
      throwsArgumentError,
    );
  });

  group('dueStatus', () {
    final today = DateTime(2026, 12, 23, 15);

    Task task({String? due, bool done = false}) => Task(
      id: 1,
      title: 't',
      done: done,
      due: due,
      createdAt: today,
    );

    test('computes overdue, today, upcoming from the clock', () {
      expect(
        TaskStore.dueStatus(task(due: '2026-12-22'), today),
        'overdue',
      );
      expect(
        TaskStore.dueStatus(task(due: '2026-12-23'), today),
        'today',
      );
      expect(
        TaskStore.dueStatus(task(due: '2026-12-24'), today),
        'upcoming',
      );
    });

    test('no due date or done tasks have no status', () {
      expect(TaskStore.dueStatus(task(), today), isNull);
      expect(
        TaskStore.dueStatus(task(due: '2026-12-22', done: true), today),
        isNull,
      );
    });
  });

  group('legacy migration', () {
    test('imports tasks.md into tasks.json and renames the old file',
        () async {
      final legacy = File('${temp.path}/tasks.md');
      await legacy.writeAsString(
        '# Tasks\n'
        '\n'
        '<!-- next-id: 4 -->\n'
        'Auto-maintained by the Sky app.\n'
        '\n'
        '- [ ] 1. Buy groceries\n'
        '- [x] 3. Call the dentist\n',
      );

      final store = TaskStore(file);
      final tasks = await store.loadAll();
      expect(tasks, hasLength(2));
      expect(tasks[0].id, 1);
      expect(tasks[0].title, 'Buy groceries');
      expect(tasks[0].done, isFalse);
      expect(tasks[0].priority, 'medium');
      expect(tasks[1].id, 3);
      expect(tasks[1].done, isTrue);

      // Ids continue from the legacy counter.
      final next = await store.add('New task');
      expect(next.id, 4);

      // The old file is preserved but out of the *.md injection.
      expect(await legacy.exists(), isFalse);
      expect(
        await File('${temp.path}/tasks.md.bak').exists(),
        isTrue,
      );
    });

    test('does not migrate when tasks.json already exists', () async {
      final store = TaskStore(file);
      await store.add('Json task');
      final legacy = File('${temp.path}/tasks.md');
      await legacy.writeAsString('- [ ] 1. Legacy task\n');

      final tasks = await store.loadAll();
      expect(tasks, hasLength(1));
      expect(tasks.single.title, 'Json task');
      expect(await legacy.exists(), isTrue); // left alone
    });
  });
}
