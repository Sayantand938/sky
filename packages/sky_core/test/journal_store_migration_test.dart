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
  final at = DateTime(2026, 12, 23, 14, 32);

  group('legacy migration', () {
    test('imports day-wise markdown files into entries.json', () async {
      // Write legacy files directly (no JSON yet).
      await journalDir.create(recursive: true);
      await File('${journalDir.path}/2026-12-20.md').writeAsString(
        '# Journal - 2026-12-20\n'
        '\n'
        'App-maintained by the Sky app - entries are added with '
        'the journal tools.\n'
        '\n'
        '### 09:15 - Me\n'
        '\n'
        'Morning walk.\n'
        '\n'
        '### 20:00 - Sky\n'
        '\n'
        'User seemed tired.\n'
        '\n',
      );
      await File('${journalDir.path}/2026-12-22.md').writeAsString(
        '# Journal - 2026-12-22\n'
        '\n'
        '### 18:30 - Me\n'
        '\n'
        'Watched a movie.\n'
        '\n',
      );

      // First load triggers the import.
      final entries = await store.loadAll();
      expect(entries, hasLength(3));
      expect(entries.map((e) => e.date).toSet(), {
        '2026-12-20',
        '2026-12-22',
      });
      final walk = entries.firstWhere((e) => e.text == 'Morning walk.');
      expect(walk.time, '09:15');
      expect(walk.author, JournalStore.authorMe);
      expect(walk.tags, isEmpty);
      final tired = entries.firstWhere(
        (e) => e.text == 'User seemed tired.',
      );
      expect(tired.author, JournalStore.authorSky);

      // Ids are assigned in date order; the JSON file now exists.
      expect(entries.map((e) => e.id), [1, 2, 3]);
      expect(await store.file.exists(), isTrue);

      // readDay renders the imported entries; new writes append.
      expect(
        await store.readDay(DateTime(2026, 12, 20)),
        contains('Morning walk.'),
      );
      await store.addEntry(
        DateTime(2026, 12, 20),
        JournalStore.authorMe,
        'Evening run.',
        at: DateTime(2026, 12, 20, 19),
      );
      expect(await store.loadAll(), hasLength(4));
      // The day renders both entries on demand; no files written.
      final rendered = await store.readDay(DateTime(2026, 12, 20));
      expect(rendered, contains('Morning walk.'));
      expect(rendered, contains('Evening run.'));
      final files = journalDir.listSync().whereType<File>().toList();
      expect(
        files.map((f) => f.uri.pathSegments.last).toSet(),
        {'entries.json', '2026-12-20.md', '2026-12-22.md'},
      ); // the two legacy files, left in place
    });

    test('does not re-import when entries.json already exists', () async {
      await store.addEntry(day, JournalStore.authorMe, 'Json entry.',
          at: at);
      // A stray legacy file appears later — it must NOT be imported.
      await journalDir.create(recursive: true);
      await File('${journalDir.path}/2026-12-01.md').writeAsString(
        '# Journal - 2026-12-01\n\n### 10:00 - Me\n\nLegacy.\n\n',
      );
      final entries = await store.loadAll();
      expect(entries, hasLength(1));
      expect(entries.single.text, 'Json entry.');
    });
  });
}
