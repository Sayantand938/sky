import 'dart:convert';
import 'dart:io';

import '../domain/periods.dart';
import '../domain/journal.dart';
import 'journal_migration.dart';
export '../domain/journal.dart';

/// Sky's journal — structured JSON entries in `memory/journal/`.
///
/// Like the time, finance and task trackers, the single source of
/// truth is a plain JSON file (`entries.json`): every entry carries
/// id, date, time, author, text, tags and createdAt, so entries are
/// searchable — by text, tags, author and date range — through the
/// typed tools and through sandboxed jq queries. Tags are how
/// specific events stay findable later ("when did I last attend a
/// marriage function?"); a future-dated entry is a schedule.
///
/// Days are rendered on demand (read_journal returns a day's entries
/// as markdown text) — no per-day files are written. Legacy
/// day-wise markdown files (written before the JSON store existed)
/// are imported into `entries.json` automatically on first load and
/// left in place.
///
/// Journal data is NOT loaded into her context every turn (it would
/// bloat it forever): only today's entries are injected by the
/// backend, and everything else is read on demand through the
/// journal tools. App-maintained: the model adds and reads entries
/// through tools; this store is the only writer (infrastructure
/// layer, AGENTS.md rule 1).
class JournalStore {
  JournalStore(this.dir);

  /// The journal directory (the Sky app uses `memory/journal/`).
  final Directory dir;

  /// Entry authors.
  static const String authorSky = 'sky';
  static const String authorMe = 'me';

  /// The JSON entries file — the single source of truth.
  File get file =>
      File('${dir.path}${Platform.pathSeparator}entries.json');

  bool _migrated = false;

  Future<Map<String, dynamic>?> _readRaw() async {
    if (!_migrated) {
      _migrated = true;
      await migrateLegacyDays(dir: dir, file: file, write: _write);
    }
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _write(Map<String, dynamic> raw) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(raw),
    );
  }


  /// All entries, in file order. A missing file yields an empty list.
  Future<List<JournalEntry>> loadAll() async {
    final raw = await _readRaw();
    if (raw == null) return [];
    final entries = raw['entries'];
    if (entries is! List) return [];
    return entries
        .whereType<Map<String, dynamic>>()
        .map(JournalEntry.fromJson)
        .toList();
  }

  /// Appends an entry. [author] must be [authorSky] or [authorMe].
  /// [at] stamps the entry time (defaults to now); [day] may be in
  /// the future (a schedule). [tags] make the entry findable later.
  /// Returns the created entry.
  Future<JournalEntry> addEntry(
    DateTime day,
    String author,
    String text, {
    DateTime? at,
    List<String> tags = const [],
  }) async {
    if (author != authorSky && author != authorMe) {
      throw ArgumentError('author must be "sky" or "me"');
    }
    if (text.trim().isEmpty) {
      throw ArgumentError('text is required');
    }
    final key = Periods.dayKey(day);
    final stamp = (at ?? DateTime.now()).toLocal();
    final time =
        '${stamp.hour.toString().padLeft(2, '0')}:'
        '${stamp.minute.toString().padLeft(2, '0')}';
    final raw = await _readRaw() ?? {'nextId': 1, 'entries': []};
    final nextId = raw['nextId'] as int? ?? 1;
    final entry = JournalEntry(
      id: nextId,
      date: key,
      time: time,
      author: author,
      text: text.trim(),
      tags: tags
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList(),
      createdAt: DateTime.now(),
    );
    final entries = [...raw['entries'] as List? ?? [], entry.toJson()];
    await _write({'nextId': nextId + 1, 'entries': entries});
    return entry;
  }

  /// Updates an entry's fields. Null means "leave unchanged".
  /// [date] must be YYYY-MM-DD, [time] HH:MM, [author] "sky" or
  /// "me", [text] non-empty. Returns false when the id does not
  /// exist.
  Future<bool> update(
    int id, {
    String? date,
    String? time,
    String? author,
    String? text,
    List<String>? tags,
  }) async {
    if (author != null && author != authorSky && author != authorMe) {
      throw ArgumentError('author must be "sky" or "me"');
    }
    if (date != null && Periods.parseDayKey(date) == null) {
      throw ArgumentError('date must be YYYY-MM-DD');
    }
    if (time != null &&
        !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) {
      throw ArgumentError('time must be HH:MM (00:00-23:59)');
    }
    if (text != null && text.trim().isEmpty) {
      throw ArgumentError('text must not be empty');
    }
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(JournalEntry.fromJson)
            .toList();
    final index = entries.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    entries[index] = entries[index].copyWith(
      date: date,
      time: time,
      author: author,
      text: text?.trim(),
      tags: tags,
    );
    await _write({
      'nextId': raw['nextId'],
      'entries': entries.map((e) => e.toJson()).toList(),
    });
    return true;
  }

  /// Deletes an entry. Returns false when the id does not exist.
  Future<bool> delete(int id) async {
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? []).whereType<Map<String, dynamic>>().toList();
    final remaining = entries.where((e) => e['id'] != id).toList();
    if (remaining.length == entries.length) return false;
    await _write({'nextId': raw['nextId'], 'entries': remaining});
    return true;
  }

  /// The day's journal as markdown text, rendered on demand from
  /// the JSON entries, or null when the day has no entries.
  Future<String?> readDay(DateTime day) async {
    final key = Periods.dayKey(day);
    final entries = await loadAll();
    if (entries.every((e) => e.date != key)) return null;
    return _renderDay(key);
  }

  Future<String> _renderDay(String key) async {
    final entries =
        (await loadAll()).where((e) => e.date == key).toList();
    final buffer = StringBuffer()
      ..writeln('# Journal - $key')
      ..writeln()
      ..writeln(
        'App-maintained by the Sky app - entries are added with '
        'the journal tools.',
      )
      ..writeln();
    for (final e in entries) {
      final who = e.author == authorSky ? 'Sky' : 'Me';
      buffer
        ..writeln('### ${e.time} - $who')
        ..writeln()
        ..writeln(e.text)
        ..writeln();
      if (e.tags.isNotEmpty) {
        buffer
          ..writeln('Tags: ${e.tags.join(', ')}')
          ..writeln();
      }
    }
    return buffer.toString();
  }

  /// Recent days with entries, newest first, each with a one-line
  /// preview of its first entry and the authors of its entries.
  /// [limit] caps the list.
  Future<List<JournalDay>> listDays({int limit = 14}) async {
    final entries = await loadAll();
    final byDay = <String, List<JournalEntry>>{};
    for (final e in entries) {
      byDay.putIfAbsent(e.date, () => []).add(e);
    }
    final days = byDay.entries.map((day) {
      final list = day.value;
      var preview = list.first.text.split('\n').first.trim();
      if (preview.length > 80) {
        preview = '${preview.substring(0, 80)}...';
      }
      final authors = <String>[];
      for (final e in list) {
        final who = e.author == authorSky ? 'Sky' : 'Me';
        if (!authors.contains(who)) authors.add(who);
      }
      return JournalDay(
        day: day.key,
        preview: preview,
        authors: authors,
      );
    }).toList()
      ..sort((a, b) => b.day.compareTo(a.day)); // newest first
    return days.take(limit).toList();
  }

  /// Entries matching every given filter, newest first. [query] is a
  /// case-insensitive substring match over text and tags; [tags]
  /// requires the entry to carry ALL of them; [from]/[to] are
  /// inclusive `YYYY-MM-DD` bounds.
  Future<List<JournalEntry>> search({
    String? query,
    List<String> tags = const [],
    String? author,
    String? from,
    String? to,
  }) async {
    final q = query?.trim().toLowerCase();
    final wanted = tags
        .map((t) => t.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toList();
    final entries = await loadAll();
    return entries.where((e) {
      if (author != null && e.author != author) return false;
      if (from != null && e.date.compareTo(from) < 0) return false;
      if (to != null && e.date.compareTo(to) > 0) return false;
      if (wanted.isNotEmpty) {
        final have = e.tags.map((t) => t.toLowerCase()).toList();
        if (!wanted.every(have.contains)) return false;
      }
      if (q != null && q.isNotEmpty) {
        final hay = '${e.text} ${e.tags.join(' ')}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.id.compareTo(a.id);
      });
  }
}
