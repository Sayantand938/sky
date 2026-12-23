import 'dart:convert';
import 'dart:io';

import '../domain/periods.dart';
import 'finance_entry_store.dart';
import 'time_entry_store.dart';

/// Sky's goals & budgets — structured JSON (`memory/goals.json`),
/// the same architecture as the time, finance, task and journal
/// trackers.
///
/// A goal is a spending limit ("spend under ₹10,000 on food this
/// month") or a time target ("10 hours of flutter per week"). The
/// model manages goals through tools (add / list / check / delete);
/// this store is the only writer, and progress is computed HERE —
/// deterministically, from the clock and the raw entries — so the
/// model never does arithmetic or date comparisons itself
/// (AGENTS.md standing principle). Ids never get reused — a counter
/// persists in the file.
class GoalStore {
  GoalStore(this.file);

  /// The goals file (the Sky app uses `memory/goals.json`).
  final File file;

  static const String fileName = 'goals.json';

  /// Goal kinds.
  static const List<String> kinds = ['spending_limit', 'time_target'];

  /// Goal periods.
  static const List<String> periods = ['week', 'month'];

  Future<Map<String, dynamic>?> _readRaw() async {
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

  /// All goals, in file order. A missing file yields an empty list.
  Future<List<Goal>> loadAll() async {
    final raw = await _readRaw();
    if (raw == null) return [];
    final entries = raw['entries'];
    if (entries is! List) return [];
    return entries
        .whereType<Map<String, dynamic>>()
        .map(Goal.fromJson)
        .toList();
  }

  /// Adds a goal with the next id. [kind] must be one of [kinds],
  /// [period] one of [periods], [target] a positive number (₹ for
  /// spending_limit, hours for time_target).
  Future<Goal> add({
    required String title,
    required String kind,
    required String category,
    required String period,
    required double target,
  }) async {
    if (!kinds.contains(kind)) {
      throw ArgumentError('kind must be spending_limit or time_target');
    }
    if (!periods.contains(period)) {
      throw ArgumentError('period must be week or month');
    }
    if (target <= 0) {
      throw ArgumentError('target must be a positive number');
    }
    if (category.trim().isEmpty) {
      throw ArgumentError('category is required');
    }
    final raw = await _readRaw() ?? {'nextId': 1, 'entries': []};
    final nextId = raw['nextId'] as int? ?? 1;
    final goal = Goal(
      id: nextId,
      title: _oneLine(title),
      kind: kind,
      category: category.trim(),
      period: period,
      target: target,
      createdAt: DateTime.now(),
    );
    final entries = [...raw['entries'] as List? ?? [], goal.toJson()];
    await _write({'nextId': nextId + 1, 'entries': entries});
    return goal;
  }

  /// Updates a goal's fields. Null means "leave unchanged".
  /// Returns false when the id does not exist.
  Future<bool> update(
    int id, {
    String? title,
    String? kind,
    String? category,
    String? period,
    double? target,
  }) async {
    if (kind != null && !kinds.contains(kind)) {
      throw ArgumentError('kind must be spending_limit or time_target');
    }
    if (period != null && !periods.contains(period)) {
      throw ArgumentError('period must be week or month');
    }
    if (target != null && target <= 0) {
      throw ArgumentError('target must be a positive number');
    }
    if (category != null && category.trim().isEmpty) {
      throw ArgumentError('category must not be empty');
    }
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(Goal.fromJson)
            .toList();
    final index = entries.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    entries[index] = entries[index].copyWith(
      title: title == null ? null : _oneLine(title),
      kind: kind,
      category: category?.trim(),
      period: period,
      target: target,
    );
    await _write({
      'nextId': raw['nextId'],
      'entries': entries.map((e) => e.toJson()).toList(),
    });
    return true;
  }

  /// Deletes a goal. Returns false when the id does not exist.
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

  /// Progress of [goal] over the week/month containing [now],
  /// computed from the raw tracking entries. Spending limits sum
  /// matching expenses; time targets sum matching durations
  /// (running timers count up to [now], clamped to the period end).
  /// States: spending — `on_track` (<80% of target), `warning`
  /// (80–100%), `exceeded` (>100%); time — `met` (target reached),
  /// `on_track` (pace at or ahead of the elapsed fraction of the
  /// period), `behind` otherwise.
  static GoalStatus computeStatus(
    Goal goal, {
    required List<TimeEntry> timeEntries,
    required List<FinanceEntry> financeEntries,
    required DateTime now,
  }) {
    final (start, end) = Periods.range(goal.period, now);
    if (goal.kind == 'spending_limit') {
      var current = 0.0;
      for (final e in financeEntries) {
        if (e.type != 'expense') continue;
        if (!_categoryMatches(e.category, goal.category)) continue;
        if (e.date.isBefore(start) || e.date.isAfter(end)) continue;
        current += e.amount;
      }
      final state = current > goal.target
          ? 'exceeded'
          : current >= goal.target * 0.8
              ? 'warning'
              : 'on_track';
      return GoalStatus(
        goal: goal,
        periodStart: start,
        periodEnd: end,
        current: current,
        state: state,
        unit: 'INR',
      );
    }
    var current = 0.0; // hours
    for (final e in timeEntries) {
      if (!_categoryMatches(e.category, goal.category)) continue;
      if (e.start.isBefore(start) || e.start.isAfter(end)) continue;
      final effectiveEnd = e.stop ?? now;
      final clampedEnd = effectiveEnd.isAfter(end) ? end : effectiveEnd;
      final duration = clampedEnd.difference(e.start);
      if (duration.isNegative) continue;
      current += duration.inSeconds / 3600;
    }
    final effectiveNow =
        now.isBefore(start) ? start : now.isAfter(end) ? end : now;
    final elapsed = effectiveNow.difference(start).inMilliseconds /
        end.difference(start).inMilliseconds;
    final state = current >= goal.target
        ? 'met'
        : goal.target > 0 && current / goal.target >= elapsed
            ? 'on_track'
            : 'behind';
    return GoalStatus(
      goal: goal,
      periodStart: start,
      periodEnd: end,
      current: current,
      state: state,
      unit: 'hours',
    );
  }

  static bool _categoryMatches(String a, String b) =>
      a.trim().toLowerCase() == b.trim().toLowerCase();

  static String _oneLine(String text) => text.split('\n').first.trim();
}

/// One tracked goal — a spending limit or a time target.
class Goal {
  const Goal({
    required this.id,
    required this.title,
    required this.kind,
    required this.category,
    required this.period,
    required this.target,
    required this.createdAt,
  });

  final int id;
  final String title;

  /// `spending_limit` or `time_target`.
  final String kind;

  /// The finance or time category this goal tracks.
  final String category;

  /// `week` or `month`.
  final String period;

  /// The ₹ limit (spending_limit) or hours (time_target).
  final double target;

  final DateTime createdAt;

  Goal copyWith({
    String? title,
    String? kind,
    String? category,
    String? period,
    double? target,
  }) =>
      Goal(
        id: id,
        title: title ?? this.title,
        kind: kind ?? this.kind,
        category: category ?? this.category,
        period: period ?? this.period,
        target: target ?? this.target,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind,
    'category': category,
    'period': period,
    'target': target,
    'createdAt': createdAt.toIso8601String(),
  };

  static Goal fromJson(Map<String, dynamic> json) => Goal(
    id: json['id'] as int,
    title: json['title'] as String,
    kind: json['kind'] as String,
    category: json['category'] as String,
    period: json['period'] as String,
    target: (json['target'] as num).toDouble(),
    createdAt: json['createdAt'] == null
        ? DateTime.now()
        : DateTime.parse(json['createdAt'] as String),
  );
}

/// Computed progress of one goal for its current period.
class GoalStatus {
  const GoalStatus({
    required this.goal,
    required this.periodStart,
    required this.periodEnd,
    required this.current,
    required this.state,
    required this.unit,
  });

  final Goal goal;
  final DateTime periodStart;
  final DateTime periodEnd;

  /// Spent ₹ (spending_limit) or tracked hours (time_target) so far.
  final double current;

  /// `on_track`, `warning`, `exceeded` (spending) or `on_track`,
  /// `behind`, `met` (time).
  final String state;

  /// `INR` or `hours`.
  final String unit;

  /// current as a percentage of the target.
  double get percentUsed =>
      goal.target <= 0 ? 0 : current / goal.target * 100;
}
