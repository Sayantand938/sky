// Task tools — execution for the agentic to-do
// list (add/list/complete/update/delete).

import '../../domain/periods.dart';
import '../task_store.dart';
import 'tool_args.dart';
export 'task_tool_schemas.dart';

/// Executes one task tool call. Returns null when [name]
/// is not a task tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeTaskTool(
  String name,
  Map<String, dynamic> args,
  TaskStore? store) async {
  switch (name) {
    case 'add_task':
      if (store == null) return 'Error: tasks are not configured';
      final title = args['title'];
      if (title is! String || title.trim().isEmpty) {
        return 'Error: title is required';
      }
      final due = args['due'];
      if (due != null &&
          (due is! String ||
              Periods.parseDayKey(due) == null)) {
        return 'Error: due must be YYYY-MM-DD';
      }
      final priority = args['priority'];
      if (priority != null &&
          (priority is! String ||
              !TaskStore.priorities.contains(priority))) {
        return 'Error: priority must be low, medium or high';
      }
      final note = args['note'];
      if (note != null && note is! String) {
        return 'Error: note must be a string';
      }
      final task = await store.add(
        title,
        due: due as String?,
        priority: priority as String? ?? 'medium',
        note: note as String?,
      );
      return 'Added task #${task.id}: ${formatTask(task)}';

    case 'list_tasks':
      if (store == null) return 'Error: tasks are not configured';
      final status = args['status'];
      if (status != null &&
          (status is! String ||
              !['open', 'done', 'all'].contains(status))) {
        return 'Error: status must be open, done or all';
      }
      final dueFrom = args['due_from'];
      final dueTo = args['due_to'];
      if (dueFrom != null &&
          (dueFrom is! String ||
              Periods.parseDayKey(dueFrom) == null)) {
        return 'Error: due_from must be YYYY-MM-DD';
      }
      if (dueTo != null &&
          (dueTo is! String ||
              Periods.parseDayKey(dueTo) == null)) {
        return 'Error: due_to must be YYYY-MM-DD';
      }
      final all = await store.loadAll();
      final filtered = all.where((t) {
        if (status == 'open' && t.done) return false;
        if (status == 'done' && !t.done) return false;
        if (dueFrom != null &&
            (t.due == null || t.due!.compareTo(dueFrom) < 0)) {
          return false;
        }
        if (dueTo != null &&
            (t.due == null || t.due!.compareTo(dueTo) > 0)) {
          return false;
        }
        return true;
      }).toList();
      if (filtered.isEmpty) {
        return all.isEmpty
            ? 'No tasks yet.'
            : 'No tasks match those filters.';
      }
      final now = DateTime.now();
      return filtered
          .map(
            (t) =>
                '#${t.id} [${t.done ? 'x' : ' '}] '
                '${formatTask(t, now: now)}',
          )
          .join('\n');

    case 'complete_task':
      if (store == null) return 'Error: tasks are not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final ok = await store.complete(id);
      return ok ? 'Completed task #$id' : 'Error: no task #$id';

    case 'update_task':
      if (store == null) return 'Error: tasks are not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final title = args['title'];
      if (title != null && title is! String) {
        return 'Error: title must be a string';
      }
      final due = args['due'];
      if (due != null &&
          (due is! String ||
              (due.isNotEmpty &&
                  Periods.parseDayKey(due) == null))) {
        return 'Error: due must be YYYY-MM-DD (or empty to clear)';
      }
      final priority = args['priority'];
      if (priority != null &&
          (priority is! String ||
              !TaskStore.priorities.contains(priority))) {
        return 'Error: priority must be low, medium or high';
      }
      final note = args['note'];
      if (note != null && note is! String) {
        return 'Error: note must be a string';
      }
      final ok = await store.update(
        id,
        title: title as String?,
        due: due as String?,
        priority: priority as String?,
        note: note as String?,
      );
      return ok ? 'Updated task #$id' : 'Error: no task #$id';

    case 'delete_task':
      if (store == null) return 'Error: tasks are not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final ok = await store.delete(id);
      return ok ? 'Deleted task #$id' : 'Error: no task #$id';

    default:
      return null;
  }
}

/// One task line for tool output: title plus due date, priority
/// (when not medium), note, and a clock-computed OVERDUE / DUE
/// TODAY marker — so the model never compares dates itself.
String formatTask(Task task, {DateTime? now}) {
  final buffer = StringBuffer(task.title);
  final meta = <String>[];
  if (task.due != null) meta.add('due ${task.due}');
  if (task.priority != 'medium') meta.add(task.priority);
  switch (TaskStore.dueStatus(task, now ?? DateTime.now())) {
    case 'overdue':
      meta.add('OVERDUE');
    case 'today':
      meta.add('DUE TODAY');
  }
  if (meta.isNotEmpty) buffer.write(' (${meta.join(', ')})');
  if (task.note != null) buffer.write(' — ${task.note}');
  return buffer.toString();
}
