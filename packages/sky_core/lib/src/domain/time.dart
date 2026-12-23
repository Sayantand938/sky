/// Time-tracking domain types — pure Dart (AGENTS.md rule 1):
/// the immutable records and summary values behind the time
/// tracker, moved out of the store so domain code never imports
/// infrastructure.
library;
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
