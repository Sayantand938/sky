// Goal tools — execution (add/list/check/update/
// delete goals) plus the goal-line formatters shared with
// the backend's system prompt.

import '../../domain/periods.dart';
import '../finance_entry_store.dart';
import '../goal_store.dart';
import '../time_entry_store.dart';
import 'tool_args.dart';
export 'goal_tool_schemas.dart';

/// Executes one goal tool call. Returns null when [name]
/// is not a goal tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeGoalTool(
  String name,
  Map<String, dynamic> args,
  GoalStore? store,
  {TimeEntryStore? timeEntries, FinanceEntryStore? financeEntries}) async {
  switch (name) {
    case 'add_goal':
      if (store == null) return 'Error: goals are not configured';
      final title = args['title'];
      final kind = args['kind'];
      final category = args['category'];
      final period = args['period'];
      final target = args['target'];
      if (title is! String || title.trim().isEmpty) {
        return 'Error: title is required';
      }
      if (kind is! String || !GoalStore.kinds.contains(kind)) {
        return 'Error: kind must be spending_limit or time_target';
      }
      if (category is! String || category.trim().isEmpty) {
        return 'Error: category is required';
      }
      if (period is! String || !GoalStore.periods.contains(period)) {
        return 'Error: period must be week or month';
      }
      if (target is! num || target <= 0) {
        return 'Error: target must be a positive number';
      }
      final goal = await store.add(
        title: title,
        kind: kind,
        category: category,
        period: period,
        target: target.toDouble(),
      );
      return 'Added goal #${goal.id}: ${goal.title}';

    case 'list_goals':
      if (store == null) return 'Error: goals are not configured';
      final all = await store.loadAll();
      if (all.isEmpty) return '(no goals yet)';
      return all.map(formatGoal).join('\n');

    case 'check_goals':
      if (store == null) return 'Error: goals are not configured';
      final timeStore = timeEntries;
      final financeStore = financeEntries;
      if (timeStore == null || financeStore == null) {
        return 'Error: time and finance tracking must be '
            'configured to check goals';
      }
      var all = await store.loadAll();
      if (args['id'] != null) {
        final id = intId(args['id']);
        if (id == null) return 'Error: integer id is required';
        all = all.where((g) => g.id == id).toList();
        if (all.isEmpty) return 'Error: no goal with id $id';
      }
      if (all.isEmpty) return '(no goals yet)';
      final time = await timeStore.loadAll();
      final finance = await financeStore.loadAll();
      final now = DateTime.now();
      return all
          .map(
            (g) => formatGoalStatus(
              GoalStore.computeStatus(
                g,
                timeEntries: time,
                financeEntries: finance,
                now: now,
              ),
            ),
          )
          .join('\n');

    case 'delete_goal':
      if (store == null) return 'Error: goals are not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final deleted = await store.delete(id);
      return deleted
          ? 'Deleted goal #$id'
          : 'Error: no goal with id $id';

    case 'update_goal':
      if (store == null) return 'Error: goals are not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final title = args['title'];
      if (title != null && title is! String) {
        return 'Error: title must be a string';
      }
      final kind = args['kind'];
      if (kind != null &&
          (kind is! String || !GoalStore.kinds.contains(kind))) {
        return 'Error: kind must be spending_limit or time_target';
      }
      final category = args['category'];
      if (category != null &&
          (category is! String || category.trim().isEmpty)) {
        return 'Error: category must be a non-empty string';
      }
      final period = args['period'];
      if (period != null &&
          (period is! String || !GoalStore.periods.contains(period))) {
        return 'Error: period must be week or month';
      }
      final targetRaw = args['target'];
      final target = targetRaw is num ? targetRaw.toDouble() : null;
      if (targetRaw != null && target == null) {
        return 'Error: target must be a number';
      }
      if (target != null && target <= 0) {
        return 'Error: target must be positive';
      }
      final ok = await store.update(
        id,
        title: title as String?,
        kind: kind as String?,
        category: category as String?,
        period: period as String?,
        target: target,
      );
      return ok
          ? 'Updated goal #$id'
          : 'Error: no goal with id $id';

    default:
      return null;
  }
}

/// One goal line for tool output.
String formatGoal(Goal g) =>
    '#${g.id} ${g.title} (${g.kind}, ${g.period}, ${g.category}, '
    'target ${g.target})';

/// One goal-progress line: current vs target with the computed
/// state and the exact period bounds — the model never does this
/// arithmetic itself.
String formatGoalStatus(GoalStatus s) {
  final g = s.goal;
  final money = g.kind == 'spending_limit';
  final current = money
      ? '₹${s.current.toStringAsFixed(0)}'
      : '${s.current.toStringAsFixed(1)}h';
  final target = money
      ? '₹${g.target.toStringAsFixed(0)}'
      : '${g.target.toStringAsFixed(0)}h';
  final pct = s.percentUsed.clamp(0, 999).toStringAsFixed(0);
  final state = s.state.toUpperCase().replaceAll('_', ' ');
  return '#${g.id} ${g.title} [${g.kind}, ${g.period}, ${g.category}]: '
      '$current of $target ($pct%) — $state '
      '(${Periods.dayKey(s.periodStart)} → ${Periods.dayKey(s.periodEnd)})';
}
