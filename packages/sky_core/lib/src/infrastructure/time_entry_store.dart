import 'dart:convert';
import 'dart:io';

import '../domain/periods.dart';

/// Sky's time tracker — app-maintained JSON
/// (`memory/time_entries.json`).
///
/// Structured data with Dart-computed summaries: the model never
/// does duration arithmetic itself — it calls the tools and this
/// store answers, so totals are always exact. Entries carry id,
/// start, stop (null = a running timer), category, tags, note,
/// createdAt and updatedAt. The file is plain JSON: human-readable
/// and editable, but never auto-injected into the model's context
/// (only `.md` files are).
class TimeEntryStore {
  TimeEntryStore(this.file);

  /// The entries file (the Sky app uses `memory/time_entries.json`).
  final File file;

  static const String fileName = 'time_entries.json';

  /// All entries, in file order. A missing file yields an empty list.
  Future<List<TimeEntry>> loadAll() async {
    final raw = await _readRaw();
    if (raw == null) return [];
    final entries = raw['entries'];
    if (entries is! List) return [];
    return entries
        .whereType<Map<String, dynamic>>()
        .map(TimeEntry.fromJson)
        .toList();
  }

  /// Adds an entry. A null [stop] means a running timer. Ids come
  /// from a persisted counter, so they are never reused.
  Future<TimeEntry> add({
    required DateTime start,
    DateTime? stop,
    required String category,
    List<String> tags = const [],
    String? note,
  }) async {
    if (category.trim().isEmpty) {
      throw ArgumentError('category is required');
    }
    if (stop != null && stop.isBefore(start)) {
      throw ArgumentError('stop must be after start');
    }
    final raw = await _readRaw() ?? {'nextId': 1, 'entries': []};
    final nextId = raw['nextId'] as int? ?? 1;
    final now = DateTime.now();
    final entry = TimeEntry(
      id: nextId,
      start: start,
      stop: stop,
      category: category.trim(),
      tags: tags,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    final entries = [...raw['entries'] as List? ?? [], entry.toJson()];
    await _write({'nextId': nextId + 1, 'entries': entries});
    return entry;
  }

  /// Stops a running entry at [at] (default now): the entry with
  /// [id], or the latest running one when [id] is null. Returns null
  /// when there is nothing to stop.
  Future<TimeEntry?> stop({int? id, DateTime? at}) async {
    final raw = await _readRaw();
    if (raw == null) return null;
    final entries =
        (raw['entries'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(TimeEntry.fromJson)
            .toList();
    final index =
        id != null
            ? entries.indexWhere((e) => e.id == id && e.stop == null)
            : entries.lastIndexWhere((e) => e.stop == null);
    if (index == -1) return null;
    final now = at ?? DateTime.now();
    final old = entries[index];
    if (now.isBefore(old.start)) {
      throw ArgumentError('stop must be after start');
    }
    final updated = old.copyWith(stop: now, updatedAt: now);
    entries[index] = updated;
    await _write({
      'nextId': raw['nextId'],
      'entries': entries.map((e) => e.toJson()).toList(),
    });
    return updated;
  }

  /// Updates an entry's fields. Null means "leave unchanged"; an
  /// empty [note] clears it. The stop-after-start invariant is
  /// validated against the (possibly new) start. Returns false when
  /// the id does not exist.
  Future<bool> update(
    int id, {
    DateTime? start,
    DateTime? stop,
    String? category,
    List<String>? tags,
    String? note,
  }) async {
    if (category != null && category.trim().isEmpty) {
      throw ArgumentError('category must not be empty');
    }
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(TimeEntry.fromJson)
            .toList();
    final index = entries.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    final updated = entries[index].copyWith(
      start: start,
      stop: stop,
      category: category?.trim(),
      tags: tags,
      note: note,
      updatedAt: DateTime.now(),
    );
    if (updated.stop != null && updated.stop!.isBefore(updated.start)) {
      throw ArgumentError('stop must be after start');
    }
    entries[index] = updated;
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

  /// Durations grouped over entries whose start falls in
  /// [from]..[to] (inclusive days, local). Running entries count up
  /// to [now] (default: the current time). Grouping is by category
  /// (default) or by day/week/month via [groupBy]; [category] and
  /// [tag] filter entries before grouping.
  Future<TimeSummary> summary(
    DateTime from,
    DateTime to, {
    DateTime? now,
    String? category,
    String? tag,
    String groupBy = 'category',
  }) async {
    if (!Periods.groupBys.contains(groupBy)) {
      throw ArgumentError(
        'group_by must be one of ${Periods.groupBys.join(', ')}',
      );
    }
    final start = DateTime(from.year, from.month, from.day);
    final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
    final reference = now ?? DateTime.now();
    final byGroup = <String, Duration>{};
    var total = Duration.zero;
    var count = 0;
    var running = 0;
    for (final entry in await loadAll()) {
      if (entry.start.isBefore(start) || entry.start.isAfter(end)) {
        continue;
      }
      if (category != null && entry.category != category) continue;
      if (tag != null && !entry.tags.contains(tag)) continue;
      final duration = entry.duration(now: reference);
      if (duration.isNegative) continue;
      final key = Periods.isPeriod(groupBy)
          ? Periods.label(entry.start, groupBy)
          : entry.category;
      byGroup.update(
        key,
        (value) => value + duration,
        ifAbsent: () => duration,
      );
      total += duration;
      count++;
      if (entry.running) running++;
    }
    return TimeSummary(
      from: start,
      to: end,
      byGroup: byGroup,
      total: total,
      entryCount: count,
      runningCount: running,
    );
  }

  /// Entries matching the given filters. [date] selects a single
  /// day; [from]/[to] select a range (pass both or neither); with
  /// neither, all entries are returned. [category] and [tag] filter
  /// further.
  Future<List<TimeEntry>> query({
    DateTime? date,
    DateTime? from,
    DateTime? to,
    String? category,
    String? tag,
  }) async {
    final entries = await loadAll();
    return entries.where((entry) {
      if (date != null) {
        if (Periods.dayKey(entry.start) != Periods.dayKey(date)) {
          return false;
        }
      } else if (from != null && to != null) {
        final start = DateTime(from.year, from.month, from.day);
        final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
        if (entry.start.isBefore(start) || entry.start.isAfter(end)) {
          return false;
        }
      }
      if (category != null && entry.category != category) return false;
      if (tag != null && !entry.tags.contains(tag)) return false;
      return true;
    }).toList();
  }

  /// "1h 05m", "45m 30s", "12s".
  static String formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    if (minutes > 0) {
      return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    }
    return '${seconds}s';
  }

  Future<Map<String, dynamic>?> _readRaw() async {
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<void> _write(Map<String, dynamic> raw) async {
    await file.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(raw),
    );
  }
}

/// One tracked time entry.
class TimeEntry {
  const TimeEntry({
    required this.id,
    required this.start,
    required this.stop,
    required this.category,
    required this.tags,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final DateTime start;

  /// Null while the timer is running.
  final DateTime? stop;
  final String category;
  final List<String> tags;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get running => stop == null;

  /// Elapsed time; running entries count up to [now].
  Duration duration({DateTime? now}) =>
      (stop ?? now ?? DateTime.now()).difference(start);

  /// [note] uses an empty-string sentinel to clear the field; null
  /// leaves every field unchanged.
  TimeEntry copyWith({
    DateTime? start,
    DateTime? stop,
    String? category,
    List<String>? tags,
    String? note,
    DateTime? updatedAt,
  }) => TimeEntry(
    id: id,
    start: start ?? this.start,
    stop: stop ?? this.stop,
    category: category ?? this.category,
    tags: tags ?? this.tags,
    note: note == null ? this.note : (note.isEmpty ? null : note),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toIso8601String(),
    'stop': stop?.toIso8601String(),
    'category': category,
    'tags': tags,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  static TimeEntry fromJson(Map<String, dynamic> json) => TimeEntry(
    id: json['id'] as int,
    start: DateTime.parse(json['start'] as String),
    stop:
        json['stop'] == null
            ? null
            : DateTime.parse(json['stop'] as String),
    category: json['category'] as String,
    tags: (json['tags'] as List? ?? []).whereType<String>().toList(),
    note: json['note'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

/// Durations grouped over a date range — by category, or by
/// day/week/month when a period group_by is used.
class TimeSummary {
  const TimeSummary({
    required this.from,
    required this.to,
    required this.byGroup,
    required this.total,
    required this.entryCount,
    required this.runningCount,
  });

  final DateTime from;
  final DateTime to;

  /// Totals per group: category names, or period labels.
  final Map<String, Duration> byGroup;
  final Duration total;
  final int entryCount;
  final int runningCount;
}
