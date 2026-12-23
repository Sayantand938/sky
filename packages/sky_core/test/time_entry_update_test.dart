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
