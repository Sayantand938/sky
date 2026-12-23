// Time-tracking tools — execution (add/stop/
// list/summary/update/delete time entries).

import '../../domain/periods.dart';
import '../time_entry_store.dart';
import 'tool_args.dart';
export 'time_tool_schemas.dart';

/// Executes one time tool call. Returns null when [name]
/// is not a time tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeTimeTool(
  String name,
  Map<String, dynamic> args,
  TimeEntryStore? store) async {
  switch (name) {
    case 'add_time_entry':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final category = args['category'];
      if (category is! String || category.trim().isEmpty) {
        return 'Error: category is required';
      }
      final startRaw = args['start'];
      final start =
          startRaw == null ? DateTime.now() : dateTimeArg(startRaw);
      if (start == null) {
        return 'Error: start must be an ISO date-time or "now"';
      }
      final stopRaw = args['stop'];
      final stop = stopRaw == null ? null : dateTimeArg(stopRaw);
      if (stopRaw != null && stop == null) {
        return 'Error: stop must be an ISO date-time or "now"';
      }
      final tagsRaw = args['tags'];
      final tags =
          tagsRaw is List
              ? tagsRaw.whereType<String>().toList()
              : <String>[];
      final note = args['note'];
      final entry = await store.add(
        start: start,
        stop: stop,
        category: category,
        tags: tags,
        note: note is String ? note : null,
      );
      return entry.running
          ? 'Started timer #${entry.id}: ${entry.category} (running)'
          : 'Added time entry #${entry.id}: ${entry.category} '
              '(${TimeEntryStore.formatDuration(entry.duration())})';

    case 'stop_time_entry':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final idRaw = args['id'];
      final id = intId(idRaw);
      if (idRaw != null && id == null) {
        return 'Error: integer id is required';
      }
      final entry = await store.stop(id: id);
      if (entry == null) {
        return id != null
            ? 'Error: no running time entry #$id'
            : 'Error: no running timer to stop';
      }
      return 'Stopped timer #${entry.id}: ${entry.category} '
          '(${TimeEntryStore.formatDuration(entry.duration())})';

    case 'list_time_entries':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final range = ToolRange();
      final rangeError = parseRangeArgs(args, range);
      if (rangeError != null) return rangeError;
      final entries = await store.query(
        date:
            range.date ??
            (range.from == null ? DateTime.now() : null),
        from: range.from,
        to: range.to,
        category: optString(args['category']),
        tag: optString(args['tag']),
      );
      if (entries.isEmpty) return 'No time entries found.';
      const cap = 50;
      final lines =
          entries.take(cap).map((e) {
            final span =
                e.running
                    ? '${e.start.toIso8601String()} -> running'
                    : '${e.start.toIso8601String()} -> '
                        '${e.stop!.toIso8601String()} '
                        '(${TimeEntryStore.formatDuration(e.duration())})';
            final tags =
                e.tags.isEmpty ? '' : ' [${e.tags.join(', ')}]';
            final note = e.note == null ? '' : ' - ${e.note}';
            return '#${e.id} ${e.category}$tags $span$note';
          }).toList();
      if (entries.length > cap) {
        lines.add('... and ${entries.length - cap} more');
      }
      return lines.join('\n');

    case 'time_summary':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final from = dateArg(args['from']);
      final to = dateArg(args['to']);
      if (from == null || to == null) {
        return 'Error: from and to are required (YYYY-MM-DD)';
      }
      final groupBy = optString(args['group_by']) ?? 'category';
      final s = await store.summary(
        from,
        to,
        category: optString(args['category']),
        tag: optString(args['tag']),
        groupBy: groupBy,
      );
      final buffer = StringBuffer(
        '${Periods.dayKey(from)} to ${Periods.dayKey(to)}'
        '${Periods.isPeriod(groupBy) ? ' (by $groupBy)' : ''}:\n',
      );
      final groups = s.byGroup.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final g in groups) {
        buffer.writeln(
          '- ${g.key}: ${TimeEntryStore.formatDuration(g.value)}',
        );
      }
      buffer.write(
        'Total: ${TimeEntryStore.formatDuration(s.total)} '
        '(${s.entryCount} entries'
        '${s.runningCount > 0 ? ', ${s.runningCount} running' : ''})',
      );
      return buffer.toString();

    case 'delete_time_entry':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final ok = await store.delete(id);
      return ok ? 'Deleted time entry #$id' : 'Error: no time entry #$id';

    case 'update_time_entry':
      if (store == null) {
        return 'Error: time tracking is not configured';
      }
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final startRaw = args['start'];
      final start = startRaw == null ? null : dateTimeArg(startRaw);
      if (startRaw != null && start == null) {
        return 'Error: start must be an ISO date-time or "now"';
      }
      final stopRaw = args['stop'];
      final stop = stopRaw == null ? null : dateTimeArg(stopRaw);
      if (stopRaw != null && stop == null) {
        return 'Error: stop must be an ISO date-time or "now"';
      }
      final category = args['category'];
      if (category != null &&
          (category is! String || category.trim().isEmpty)) {
        return 'Error: category must be a non-empty string';
      }
      final tagsRaw = args['tags'];
      final tags =
          tagsRaw is List ? tagsRaw.whereType<String>().toList() : null;
      final note = args['note'];
      if (note != null && note is! String) {
        return 'Error: note must be a string';
      }
      final ok = await store.update(
        id,
        start: start,
        stop: stop,
        category: category as String?,
        tags: tags,
        note: note as String?,
      );
      return ok
          ? 'Updated time entry #$id'
          : 'Error: no time entry #$id';

    default:
      return null;
  }
}
