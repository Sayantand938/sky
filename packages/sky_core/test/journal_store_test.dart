import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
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
    expect(Periods.dayKey(DateTime(2026, 1, 5)), '2026-01-05');
    expect(Periods.dayKey(day), '2026-12-23');
  });
  test('parseDayKey accepts real dates and rejects the rest', () {
    expect(Periods.parseDayKey('2026-12-23'), day);
    expect(Periods.parseDayKey('2026-02-31'), isNull); // overflow
    expect(Periods.parseDayKey('2026-1-5'), isNull);
    expect(Periods.parseDayKey('yesterday'), isNull);
    expect(Periods.parseDayKey(''), isNull);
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
}
