import 'dart:io';

/// Engine-level seeding for Sky's own memory files.
///
/// `memory/` is gitignored (personal data stays local), so a fresh
/// clone starts with an empty memory directory. This writes the
/// starter template for agents.md — Sky's own operating manual —
/// only when the file is missing; existing files are never
/// overwritten. Called by MistralSkyEngine.seedMemory() on the live
/// path only (never in tests, which inject a fake engine).
///
/// The file name is lowercase `agents.md` on purpose: MemoryStore
/// slugifies every name to lowercase, so the memory tools find it
/// on case-sensitive filesystems.
const String agentsMdTemplate = '''# How I work — my own operating manual

<!-- Sky: this file is YOUR operating manual — not the user's file,
     yours. It is loaded into your context every turn, like me.md.
     Maintain it yourself as you learn: how he likes to be talked to
     (reply length, tone, format), conventions that work between
     you, lessons from mistakes, anything that makes you better at
     being his friend. patch_memory_file for small additions,
     save_person_memory for larger rewrites. The app protects this
     file from deletion. Keep it short — it loads every turn.
     Remove these comments once the sections have real content. -->

## How he likes to be talked to
<!-- Sky: reply length, tone, format preferences — as you learn them. -->

## Conventions & lessons
<!-- Sky: what worked, what didn't, your own notes on helping him
     better. -->
''';

/// Writes the starter templates into [dir] for any file that does
/// not exist yet. [dir] is required — always pass the resolved base
/// data directory (see storage_paths.dart), never a relative path.
Future<void> seedMemoryTemplates({required Directory dir}) async {
  final memory = dir;
  final agents =
      File('${memory.path}${Platform.pathSeparator}agents.md');
  if (!await agents.exists()) {
    await agents.create(recursive: true);
    await agents.writeAsString(agentsMdTemplate);
  }
}
