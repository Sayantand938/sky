/// Task domain types — pure Dart (AGENTS.md rule 1): the
/// immutable record behind the to-do tracker, moved out of the
/// store so domain code never imports infrastructure.
library;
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
