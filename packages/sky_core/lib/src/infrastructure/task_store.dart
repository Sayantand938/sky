import 'dart:convert';
import 'dart:io';

import '../domain/periods.dart';

/// Sky's agentic to-do list — structured JSON
/// (`memory/tasks.json`), the same architecture as the time,
/// finance and journal trackers.
///
/// Each task carries id, title, done, an optional due date
/// (`YYYY-MM-DD`), a priority (low/medium/high), an optional note
/// and createdAt — so "what's due this week" and "what's overdue"
/// are exact queries, not model guesswork. The backend renders the
/// open tasks into her context every turn (with overdue / due-today
/// markers computed from the clock), so she can act on them
/// proactively. Ids never get reused — a counter persists in the
/// file.
///
/// App-maintained: the model manages tasks through tools (add /
/// list / complete / update / delete); this store is the only
/// writer (infrastructure layer, AGENTS.md rule 1). A legacy
/// `tasks.md` (the old markdown format) is imported into the JSON
/// file automatically on first load and renamed to `tasks.md.bak`.
class TaskStore {
  TaskStore(this.file);

  /// The tasks file (the Sky app uses `memory/tasks.json`).
  final File file;

  /// File name — the old `tasks.md` slug stays protected in
  /// MemoryStore so the memory tools cannot recreate it.
  static const String fileName = 'tasks.json';

  /// Priorities, cheapest first.
  static const List<String> priorities = ['low', 'medium', 'high'];

  bool _migrated = false;

  Future<Map<String, dynamic>?> _readRaw() async {
    await _migrateIfNeeded();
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

  /// One-time import of the legacy markdown task list. Runs on
  /// first load when the JSON file does not exist yet.
  Future<void> _migrateIfNeeded() async {
    if (_migrated) return;
    _migrated = true;
    if (await file.exists()) return;
    final legacy = File(
      '${file.parent.path}${Platform.pathSeparator}tasks.md',
    );
    if (!await legacy.exists()) return;
    final tasks = <Map<String, dynamic>>[];
    var nextId = 1;
    for (final line in await legacy.readAsLines()) {
      final idMatch = RegExp(
        r'<!-- next-id: (\d+) -->',
      ).firstMatch(line);
      if (idMatch != null) {
        nextId = int.parse(idMatch.group(1)!);
        continue;
      }
      final match = RegExp(
        r'^- \[( |x)\] (\d+)\. (.*)$',
      ).firstMatch(line.trim());
      if (match != null) {
        tasks.add({
          'id': int.parse(match.group(2)!),
          'title': match.group(3)!,
          'done': match.group(1) == 'x',
          'due': null,
          'priority': 'medium',
          'note': null,
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
    }
    if (tasks.isEmpty) return;
    await _write({'nextId': nextId, 'entries': tasks});
    // Keep the old file for reference, but out of the memory
    // injection (only *.md files are auto-loaded).
    await legacy.rename(
      '${legacy.path}.bak',
    );
  }

  /// All tasks, in file order. A missing file yields an empty list.
  Future<List<Task>> loadAll() async {
    final raw = await _readRaw();
    if (raw == null) return [];
    final entries = raw['entries'];
    if (entries is! List) return [];
    return entries
        .whereType<Map<String, dynamic>>()
        .map(Task.fromJson)
        .toList();
  }

  /// Adds a task with the next id. Titles are kept to one line.
  /// [due] must be `YYYY-MM-DD` when given; [priority] must be one
  /// of [priorities] (default medium).
  Future<Task> add(
    String title, {
    String? due,
    String priority = 'medium',
    String? note,
  }) async {
    if (!priorities.contains(priority)) {
      throw ArgumentError('priority must be low, medium or high');
    }
    if (due != null && Periods.parseDayKey(due) == null) {
      throw ArgumentError('due must be YYYY-MM-DD');
    }
    final raw = await _readRaw() ?? {'nextId': 1, 'entries': []};
    final nextId = raw['nextId'] as int? ?? 1;
    final task = Task(
      id: nextId,
      title: _oneLine(title),
      done: false,
      due: due,
      priority: priority,
      note: note == null || note.trim().isEmpty
          ? null
          : note.trim(),
      createdAt: DateTime.now(),
    );
    final entries = [...raw['entries'] as List? ?? [], task.toJson()];
    await _write({'nextId': nextId + 1, 'entries': entries});
    return task;
  }

  /// Marks a task done. Returns false when the id does not exist.
  Future<bool> complete(int id) async {
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries = (raw['entries'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final index = entries.indexWhere((e) => e['id'] == id);
    if (index == -1) return false;
    entries[index] = {
      ...entries[index],
      'done': true,
    };
    await _write({
      'nextId': raw['nextId'] as int? ?? 1,
      'entries': entries,
    });
    return true;
  }

  /// Updates a task's fields. Null means "leave unchanged"; an
  /// empty string for [due] or [note] clears the field. Returns
  /// false when the id does not exist.
  Future<bool> update(
    int id, {
    String? title,
    String? due,
    String? priority,
    String? note,
  }) async {
    if (priority != null && !priorities.contains(priority)) {
      throw ArgumentError('priority must be low, medium or high');
    }
    if (due != null &&
        due.isNotEmpty &&
        Periods.parseDayKey(due) == null) {
      throw ArgumentError('due must be YYYY-MM-DD');
    }
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries = (raw['entries'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final index = entries.indexWhere((e) => e['id'] == id);
    if (index == -1) return false;
    final current = Task.fromJson(entries[index]);
    entries[index] = current
        .copyWith(
          title: title == null ? null : _oneLine(title),
          due: due,
          priority: priority,
          note: note,
        )
        .toJson();
    await _write({
      'nextId': raw['nextId'] as int? ?? 1,
      'entries': entries,
    });
    return true;
  }

  /// Deletes a task. Returns false when the id does not exist.
  Future<bool> delete(int id) async {
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries = (raw['entries'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final remaining = entries.where((e) => e['id'] != id).toList();
    if (remaining.length == entries.length) return false;
    await _write({
      'nextId': raw['nextId'] as int? ?? 1,
      'entries': remaining,
    });
    return true;
  }

  /// Due status of an open task relative to [today]: `overdue`,
  /// `today`, `upcoming`, or null when the task has no due date or
  /// is already done. Computed here so the model never does date
  /// comparisons itself.
  static String? dueStatus(Task task, DateTime today) {
    if (task.done || task.due == null) return null;
    final todayKey = Periods.dayKey(today);
    if (task.due!.compareTo(todayKey) < 0) return 'overdue';
    if (task.due == todayKey) return 'today';
    return 'upcoming';
  }

  static String _oneLine(String text) => text.split('\n').first.trim();
}

/// One to-do item.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.done,
    this.due,
    this.priority = 'medium',
    this.note,
    required this.createdAt,
  });

  final int id;
  final String title;
  final bool done;

  /// Optional due date, `YYYY-MM-DD`.
  final String? due;

  /// `low`, `medium` (default) or `high`.
  final String priority;

  final String? note;
  final DateTime createdAt;

  /// [due] and [note] use an empty-string sentinel to clear the
  /// field; null leaves it unchanged.
  Task copyWith({
    String? title,
    String? due,
    String? priority,
    String? note,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        done: done,
        due: due == null
            ? this.due
            : due.isEmpty
                ? null
                : due,
        priority: priority ?? this.priority,
        note: note == null
            ? this.note
            : note.isEmpty
                ? null
                : note,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'done': done,
    'due': due,
    'priority': priority,
    'note': note,
    'createdAt': createdAt.toIso8601String(),
  };

  static Task fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as int,
    title: json['title'] as String,
    done: json['done'] as bool? ?? false,
    due: json['due'] as String?,
    priority: json['priority'] as String? ?? 'medium',
    note: json['note'] as String?,
    createdAt: json['createdAt'] == null
        ? DateTime.now()
        : DateTime.parse(json['createdAt'] as String),
  );
}
