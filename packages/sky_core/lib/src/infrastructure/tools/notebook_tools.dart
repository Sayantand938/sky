// Notebook tools — execution for Sky's private
// notebook (read/write).

import '../notebook_store.dart';
export 'notebook_tool_schemas.dart';

/// Executes one notebook tool call. Returns null when [name]
/// is not a notebook tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeNotebookTool(
  String name,
  Map<String, dynamic> args,
  NotebookStore? store) async {
  switch (name) {
    case 'read_notebook':
      if (store == null) {
        return 'Error: notebook is not configured';
      }
      final content = await store.read();
      return content.isEmpty
          ? '(Your notebook is empty.)'
          : content;

    case 'write_notebook':
      if (store == null) {
        return 'Error: notebook is not configured';
      }
      final text = args['text'];
      if (text is! String || text.trim().isEmpty) {
        return 'Error: text is required';
      }
      final mode = args['mode'];
      if (mode != null &&
          (mode is! String ||
              !['append', 'overwrite'].contains(mode))) {
        return 'Error: mode must be append or overwrite';
      }
      if (mode == 'overwrite') {
        await store.overwrite(text);
        return 'Notebook overwritten.';
      }
      await store.append(text);
      return 'Added to your notebook.';

    default:
      return null;
  }
}
