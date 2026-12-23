import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';


void main() {
  late Directory temp;
  late Directory journalDir;
  late JournalStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('journal_store_test');
    journalDir = Directory('${temp.path}/journal');
    store = JournalStore(journalDir);
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  final day = DateTime(2026, 12, 23);

  group('update', () {
    test('edits text, tags and author in place', () async {
      final entry = await store.addEntry(
        day,
        'me',
        'old text',
        tags: ['a'],
      );
      final ok = await store.update(
        entry.id,
        text: 'new text',
        tags: ['b', 'c'],
        author: 'sky',
      );
      expect(ok, isTrue);

      final loaded = (await store.loadAll()).single;
      expect(loaded.text, 'new text');
      expect(loaded.tags, ['b', 'c']);
      expect(loaded.author, 'sky');
      expect(loaded.date, '2026-12-23'); // untouched
    });

    test('moves an entry to another day and time', () async {
      final entry = await store.addEntry(day, 'me', 'x');
      expect(
        await store.update(entry.id, date: '2026-12-24', time: '09:30'),
        isTrue,
      );
      final loaded = (await store.loadAll()).single;
      expect(loaded.date, '2026-12-24');
      expect(loaded.time, '09:30');
    });

    test('validates fields; false for unknown id', () async {
      final entry = await store.addEntry(day, 'me', 'x');
      await expectLater(
        store.update(entry.id, author: 'bob'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(entry.id, date: 'nope'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(entry.id, time: '25:99'),
        throwsArgumentError,
      );
      await expectLater(
        store.update(entry.id, text: ' '),
        throwsArgumentError,
      );
      expect(await store.update(99, text: 'x'), isFalse);
    });
  });
  group('delete', () {
    test('removes the entry; false for unknown id', () async {
      final entry = await store.addEntry(day, 'me', 'x');
      expect(await store.delete(entry.id), isTrue);
      expect(await store.loadAll(), isEmpty);
      expect(await store.delete(entry.id), isFalse);
    });
  });
}
