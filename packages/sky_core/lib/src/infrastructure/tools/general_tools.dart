// General tools — calculate (exact arithmetic) and jq_query
// (read-only jq over the tracking JSON files).

import 'dart:io';

import '../../domain/calculator.dart';
import '../jq_runner.dart';
export 'general_tool_schemas.dart';

/// Executes one general tool call. Returns null when [name]
/// is not a general tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeGeneralTool(
  String name,
  Map<String, dynamic> args,
  {JqRunner? jq, Map<String, File?> files = const {}}) async {
  switch (name) {
    case 'jq_query':
      final runner = jq;
      if (runner == null) return 'Error: jq is not configured';
      final filter = args['filter'];
      if (filter is! String || filter.trim().isEmpty) {
        return 'Error: filter is required';
      }
      final File? file = switch (args['file']) {
        'time_entries' => files['time_entries'],
        'finance_entries' => files['finance_entries'],
        'journal_entries' => files['journal_entries'],
        'tasks' => files['tasks'],
        'goals' => files['goals'],
        _ => null,
      };
      if (file == null) {
        return 'Error: file must be "time_entries", '
            '"finance_entries", "journal_entries", "tasks" or '
            '"goals" (and that tracker must be configured)';
      }
      final result = await runner.run(filter, file);
      final error = result.error;
      if (error != null) return 'Error: $error';
      final output = (result.output ?? '').trim();
      if (output.isEmpty) return '(no output)';
      const cap = 4000;
      return output.length > cap
          ? '${output.substring(0, cap)}\n... (truncated)'
          : output;

    case 'calculate':
      final expression = args['expression'];
      if (expression is! String || expression.trim().isEmpty) {
        return 'Error: expression is required';
      }
      try {
        return '= ${Calculator.format(Calculator.evaluate(expression))}';
      } on FormatException catch (e) {
        return 'Error: ${e.message}';
      }

    default:
      return null;
  }
}
