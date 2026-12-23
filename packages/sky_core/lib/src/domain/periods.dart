/// Period grouping for the summary tools — pure date logic (domain
/// layer, AGENTS.md rule 1).
///
/// Used by the time and finance stores to group totals by day, week
/// (Monday-start) or month, so the model never computes periods or
/// ranges itself.
class Periods {
  /// Valid `group_by` values for the summary tools.
  static const List<String> groupBys = [
    'category',
    'day',
    'week',
    'month',
  ];

  /// Whether [groupBy] groups by a time period (rather than by
  /// category).
  static bool isPeriod(String groupBy) =>
      groupBy == 'day' || groupBy == 'week' || groupBy == 'month';

  /// Local `YYYY-MM-DD` day key.
  static String dayKey(DateTime day) {
    final local = day.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final date = local.day.toString().padLeft(2, '0');
    return '${local.year}-$month-$date';
  }

  /// Parses a `YYYY-MM-DD` day key (local time). Returns null when
  /// the key is malformed or not a real date (e.g. 2026-02-31).
  static DateTime? parseDayKey(String key) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) return null;
    final parts = key.split('-').map(int.parse).toList();
    final day = DateTime(parts[0], parts[1], parts[2]);
    return dayKey(day) == key ? day : null;
  }

  /// Label of the period containing [day] for [groupBy]:
  /// day -> '2026-12-23', week -> 'week of 2026-12-21' (the Monday
  /// of the containing week), month -> '2026-12'. Throws
  /// [ArgumentError] for any other groupBy.
  static String label(DateTime day, String groupBy) {
    final local = day.toLocal();
    switch (groupBy) {
      case 'day':
        return dayKey(local);
      case 'week':
        final monday = local.subtract(
          Duration(days: local.weekday - 1),
        );
        return 'week of ${dayKey(monday)}';
      case 'month':
        final month = local.month.toString().padLeft(2, '0');
        return '${local.year}-$month';
      default:
        throw ArgumentError('unknown group_by "$groupBy"');
    }
  }

  /// The [start, end] bounds of the week (Monday 00:00 through
  /// Sunday 23:59:59.999) or month (1st 00:00 through last day
  /// 23:59:59.999) containing [day] — used by goal progress
  /// computation so the model never works out period bounds itself.
  /// Throws [ArgumentError] for any other period.
  static (DateTime, DateTime) range(String period, DateTime day) {
    final local = day.toLocal();
    switch (period) {
      case 'week':
        final monday = DateTime(local.year, local.month, local.day)
            .subtract(Duration(days: local.weekday - 1));
        final end = monday
            .add(const Duration(days: 7))
            .subtract(const Duration(milliseconds: 1));
        return (monday, end);
      case 'month':
        final first = DateTime(local.year, local.month);
        final end = DateTime(local.year, local.month + 1)
            .subtract(const Duration(milliseconds: 1));
        return (first, end);
      default:
        throw ArgumentError('unknown period "$period"');
    }
  }
}
