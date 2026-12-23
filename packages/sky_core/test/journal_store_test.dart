import 'dart:convert';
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

  test('dayKey formats local YYYY-MM-DD', () {
    expect(JournalStore.dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(JournalStore.dayKey(day), '2026-12-23');
  });

  test('parseDayKey accepts real dates and rejects the rest', () {
    expect(JournalStore.parseDayKey('2026-12-23'), day);
    expect(JournalStore.parseDayKey('2026-02-31'), isNull); // overflow
    expect(JournalStore.parseDayKey('2026-1-5'), isNull);
    expect(JournalStore.parseDayKey('yesterday'), isNull);
    expect(JournalStore.parseDayKey(''), isNull);
  });

  test('addEntry writes a JSON record; days render on demand', () async {
    final entry = await store.addEntry(
      day,
      JournalStore.authorSky,
      'First thoughts.',
      at: at,
      tags: ['sky-app', 'milestone'],
    );

    // The returned value is the created entry.
    expect(entry.id, 1);
    expect(entry.date, '2026-12-23');
    expect(entry.time, '14:32');

    // No per-day files are written — only entries.json exists.
    final files = journalDir.listSync().whereType<File>().toList();
    expect(
      files.map((f) => f.uri.pathSegments.last).toList(),
      ['entries.json'],
    );

    // The JSON record is the source of truth.
    final raw =
        jsonDecode(await store.file.readAsString())
            as Map<String, dynamic>;
    final entries = raw['entries'] as List;
    expect(entries, hasLength(1));
    final json = entries.first as Map<String, dynamic>;
    expect(json['id'], 1);
    expect(json['date'], '2026-12-23');
    expect(json['time'], '14:32');
    expect(json['author'], 'sky');
    expect(json['text'], 'First thoughts.');
    expect(json['tags'], ['sky-app', 'milestone']);
    expect(raw['nextId'], 2);

    // readDay renders the day as markdown text on demand.
    final rendered = await store.readDay(day);
    expect(rendered, contains('# Journal - 2026-12-23'));
    expect(rendered, contains('### 14:32 - Sky'));
    expect(rendered, contains('First thoughts.'));
    expect(rendered, contains('Tags: sky-app, milestone'));
  });

  test('entries append to the same day, authors stamped', () async {
    await store.addEntry(
      day,
      JournalStore.authorMe,
      'My dictated entry.',
      at: at,
    );
    await store.addEntry(
      day,
      JournalStore.authorSky,
      'My reflection.',
      at: DateTime(2026, 12, 23, 18, 5),
    );

    final content = await store.readDay(day);
    expect(content, contains('### 14:32 - Me'));
    expect(content, contains('### 18:05 - Sky'));
    expect(content, contains('My dictated entry.'));
    expect(content, contains('My reflection.'));

    // Only the JSON file exists — no per-day files.
    final files = journalDir.listSync().whereType<File>().toList();
    expect(
      files.map((f) => f.uri.pathSegments.last).toList(),
      ['entries.json'],
    );
    expect(await store.loadAll(), hasLength(2));
  });

  test('readDay returns null for a day without entries', () async {
    expect(await store.readDay(day), isNull);
  });

  test('invalid author throws', () async {
    await expectLater(
      store.addEntry(day, 'someone', 'x', at: at),
      throwsArgumentError,
    );
  });

  test('empty text throws', () async {
    await expectLater(
      store.addEntry(day, JournalStore.authorMe, '  ', at: at),
      throwsArgumentError,
    );
  });

  test('backfilling a past day and future schedules both work', () async {
    final past = DateTime(2026, 12, 20);
    final future = DateTime(2027, 1, 5);
    await store.addEntry(
      past,
      JournalStore.authorMe,
      'Long walk.',
      at: at,
    );
    await store.addEntry(
      future,
      JournalStore.authorMe,
      'Dentist appointment.',
      at: at,
      tags: ['schedule', 'health'],
    );

    expect(await store.readDay(past), contains('Long walk.'));
    expect(await store.readDay(day), isNull);
    expect(
      await store.readDay(future),
      contains('Dentist appointment.'),
    );
  });

  test('listDays returns recent days newest first with previews', () async {
    await store.addEntry(
      DateTime(2026, 12, 20),
      JournalStore.authorMe,
      'Oldest entry.',
      at: at,
    );
    await store.addEntry(
      day,
      JournalStore.authorSky,
      'Newest entry here.',
      at: at,
    );
    await store.addEntry(
      DateTime(2026, 12, 22),
      JournalStore.authorMe,
      'Middle entry.',
      at: at,
    );

    final days = await store.listDays();
    expect(days.map((d) => d.day), [
      '2026-12-23',
      '2026-12-22',
      '2026-12-20',
    ]);
    expect(days.first.preview, 'Newest entry here.');
    expect(days.first.authors, ['Sky']);
    expect(days[1].authors, ['Me']);
    expect(days[2].authors, ['Me']);

    final limited = await store.listDays(limit: 2);
    expect(limited.map((d) => d.day), ['2026-12-23', '2026-12-22']);
  });

  test('listDays dedupes authors across multiple entries in a day',
      () async {
    await store.addEntry(day, JournalStore.authorMe, 'Morning.', at: at);
    await store.addEntry(day, JournalStore.authorSky, 'Thoughts.', at: at);
    await store.addEntry(day, JournalStore.authorMe, 'Evening.', at: at);

    final days = await store.listDays();
    expect(days.single.authors, ['Me', 'Sky']);
  });

  test('listDays on a missing directory returns empty', () async {
    expect(await store.listDays(), isEmpty);
  });

  group('search', () {
    setUp(() async {
      await store.addEntry(
        DateTime(2026, 11, 2),
        JournalStore.authorMe,
        'Attended Priya\'s marriage function. Ate biriyani till I '
            'could not walk.',
        at: DateTime(2026, 11, 2, 21),
        tags: ['marriage', 'food', 'biriyani'],
      );
      await store.addEntry(
        DateTime(2026, 12, 10),
        JournalStore.authorMe,
        'Cousin\'s engagement dinner — more biriyani.',
        at: DateTime(2026, 12, 10, 22),
        tags: ['family', 'food', 'biriyani'],
      );
      await store.addEntry(
        DateTime(2026, 12, 23),
        JournalStore.authorSky,
        'User seems stressed about the launch.',
        at: at,
        tags: ['reflection'],
      );
      await store.addEntry(
        DateTime(2027, 1, 15),
        JournalStore.authorMe,
        'Rohit\'s marriage reception.',
        at: at,
        tags: ['marriage', 'schedule'],
      );
    });

    test('finds past events by tag, newest first', () async {
      final matches = await store.search(tags: ['marriage']);
      expect(matches.map((e) => e.date), [
        '2027-01-15', // future schedule first (newest date)
        '2026-11-02',
      ]);
    });

    test('requires ALL tags to match', () async {
      final matches = await store.search(
        tags: ['marriage', 'biriyani'],
      );
      expect(matches.map((e) => e.date), ['2026-11-02']);
    });

    test('matches text case-insensitively, tags included', () async {
      final byText = await store.search(query: 'BIRIYANI');
      expect(byText.map((e) => e.date), ['2026-12-10', '2026-11-02']);
      final byTagText = await store.search(query: 'engagement');
      expect(byTagText.map((e) => e.date), ['2026-12-10']);
    });

    test('filters by author', () async {
      final mine = await store.search(author: JournalStore.authorMe);
      expect(mine, hasLength(3));
      final sky = await store.search(author: JournalStore.authorSky);
      expect(sky.single.text, contains('stressed'));
    });

    test('filters by inclusive date range', () async {
      final last30 = await store.search(
        from: '2026-12-01',
        to: '2026-12-31',
      );
      expect(last30.map((e) => e.date), ['2026-12-23', '2026-12-10']);
      final upcoming = await store.search(from: '2027-01-01');
      expect(upcoming.single.date, '2027-01-15');
    });

    test('combines filters', () async {
      final matches = await store.search(
        query: 'biriyani',
        author: JournalStore.authorMe,
        to: '2026-11-30',
      );
      expect(matches.single.date, '2026-11-02');
    });

    test('no matches yields an empty list', () async {
      expect(await store.search(query: 'nonexistent'), isEmpty);
    });
  });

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
