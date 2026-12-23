// Report tools — execution for write_report_file
// (one-page HTML reports into reports/).

import '../report_store.dart';
export 'report_tool_schemas.dart';

/// Executes one report tool call. Returns null when [name]
/// is not a report tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeReportTool(
  String name,
  Map<String, dynamic> args,
  ReportStore? store) async {
  switch (name) {
    case 'write_report_file':
      if (store == null) return 'Error: reports are not configured';
      final filename = args['filename'];
      final html = args['html'];
      if (filename is! String || filename.trim().isEmpty) {
        return 'Error: filename is required';
      }
      if (html is! String || html.trim().isEmpty) {
        return 'Error: html is required';
      }
      final file = await store.write(filename, html);
      final name = file.uri.pathSegments.last;
      return 'Wrote reports/$name (${file.lengthSync()} bytes, '
          'sanitized) — now include a line containing only '
          '[[report:$name]] in your reply so the app shows the '
          'file card';

    default:
      return null;
  }
}
