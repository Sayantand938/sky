// Memory tools — execution for Sky's permanent
// markdown memory (save/read/delete/patch person files).
// Part of the MistralSkyBackend split: each domain owns its
// tools so edits stay surgical (AGENTS.md).

import '../memory_store.dart';
export 'memory_tool_schemas.dart';

/// Executes one memory tool call. Returns null when [name]
/// is not a memory tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeMemoryTool(
  String name,
  Map<String, dynamic> args,
  MemoryStore? store) async {
  switch (name) {
    case 'save_person_memory':
      if (store == null) return 'Error: memory is not configured';
      final person = args['person'];
      final markdown = args['markdown'];
      if (person is! String ||
          person.trim().isEmpty ||
          markdown is! String) {
        return 'Error: person and markdown are required';
      }
      final summary = args['summary'];
      final file = await store.save(
        person,
        markdown,
        summary: summary is String ? summary : null,
      );
      return 'Saved ${file.uri.pathSegments.last} (index updated)';

    case 'read_memory_file':
      if (store == null) return 'Error: memory is not configured';
      final person = args['person'];
      if (person is! String || person.trim().isEmpty) {
        return 'Error: person is required';
      }
      final content = await store.read(person);
      return content ?? 'Error: no memory file for "$person"';

    case 'delete_memory_file':
      if (store == null) return 'Error: memory is not configured';
      final person = args['person'];
      if (person is! String || person.trim().isEmpty) {
        return 'Error: person is required';
      }
      final deleted = await store.delete(person);
      return deleted
          ? 'Deleted the memory file for "$person" (index updated)'
          : 'Error: no memory file for "$person"';

    case 'patch_memory_file':
      if (store == null) return 'Error: memory is not configured';
      final person = args['person'];
      final patch = args['patch'];
      if (person is! String ||
          person.trim().isEmpty ||
          patch is! String ||
          patch.trim().isEmpty) {
        return 'Error: person and patch are required';
      }
      try {
        final file = await store.patch(person, patch);
        return 'Patched ${file.uri.pathSegments.last}';
      } on FormatException catch (e) {
        return 'Error: ${e.message}';
      }

    default:
      return null;
  }
}
