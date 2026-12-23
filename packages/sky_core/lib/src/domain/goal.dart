/// Goal domain types — pure Dart (AGENTS.md rule 1): the
/// immutable records behind goal tracking, moved out of the store
/// so domain code never imports infrastructure.
library;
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
