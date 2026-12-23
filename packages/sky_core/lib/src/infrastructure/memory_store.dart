import 'dart:io';

import '../domain/memory_patch.dart';

/// Markdown memory files about people — Sky's permanent memory.
///
/// A flat directory of `.md` files: `me.md` is the user, every other
/// file is a person Sky has come across, and `index.md` is an
/// auto-maintained index of what each file holds. The model manages
/// memory through tools (read / save / delete); this store is the
/// only code allowed to touch the filesystem (infrastructure layer,
/// AGENTS.md rule 1).
class MemoryStore {
  MemoryStore(this.dir);

  /// The memory directory (the Sky app uses `memory/` at the project
  /// root, resolved against the working directory).
  final Directory dir;

  /// The auto-maintained index file name. The model cannot save or
  /// delete it directly — the app rebuilds it on every change.
  static const String indexFileName = 'index.md';

  static const String _indexSlug = 'index';

  /// Slugs the model cannot save or delete with the memory tools —
  /// app-maintained files (the index, the task list and the journal
  /// directory name).
  static const Set<String> protectedSlugs = {
    _indexSlug,
    'tasks',
    'journal',
    'time-entries',
    'finance-entries',
    'notebook',
  };

  /// Slugs hidden from context injection and the memory index —
  /// Sky's private notebook is read only through its own tools, never
  /// auto-loaded and never listed.
  static const Set<String> hiddenSlugs = {'notebook'};

  /// Slugs the model cannot DELETE — [protectedSlugs] plus her own
  /// operating manual (agents.md). Unlike the protected slugs she
  /// CAN read, patch and rewrite agents.md through the memory tools
  /// (it is her manual, she maintains it); the app only refuses to
  /// let her delete it.
  static const Set<String> deleteProtectedSlugs = {
    ...protectedSlugs,
    'agents',
  };

  /// Loads every `.md` file (including the index), sorted by name,
  /// except hidden slugs (Sky's private notebook). A missing
  /// directory yields an empty list.
  Future<List<MemoryEntry>> loadAll() async {
    if (!await dir.exists()) return [];
    final entries = <MemoryEntry>[];
    await for (final entity in dir.list()) {
      if (entity is File && entity.path.endsWith('.md')) {
        final name = entity.uri.pathSegments.last;
        final slug = name.substring(0, name.length - '.md'.length);
        if (hiddenSlugs.contains(slug)) continue;
        entries.add(
          MemoryEntry(
            name: name,
            content: await entity.readAsString(),
          ),
        );
      }
    }
    entries.sort((a, b) => a.name.compareTo(b.name));
    return entries;
  }

  /// Reads one person's file. Accepts a name or a file name
  /// ("Priya" or "priya.md"). Returns null when missing.
  Future<String?> read(String person) async {
    final file = _fileFor(person);
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// Writes (or overwrites) a person's file and rebuilds the index.
  /// [summary] is a one-line description of the file's contents,
  /// shown in the index.
  Future<File> save(
    String person,
    String markdown, {
    String? summary,
  }) async {
    final slug = slugify(person);
    if (protectedSlugs.contains(slug)) {
      throw ArgumentError('$slug.md is auto-maintained');
    }
    final file = _fileForSlug(slug);
    await file.create(recursive: true);
    await file.writeAsString(markdown);
    await _rebuildIndex(changedSlug: slug, changedSummary: summary);
    return file;
  }

  /// Deletes a person's file and rebuilds the index. Returns false
  /// when the file did not exist. Throws [ArgumentError] for
  /// [deleteProtectedSlugs] — app-maintained files and her own
  /// agents.md manual cannot be deleted (agents.md stays editable
  /// through save/patch).
  Future<bool> delete(String person) async {
    final slug = slugify(person);
    if (deleteProtectedSlugs.contains(slug)) {
      throw ArgumentError('$slug.md is protected and cannot be deleted');
    }
    final file = _fileForSlug(slug);
    if (!await file.exists()) return false;
    await file.delete();
    await _rebuildIndex();
    return true;
  }

  /// Applies a surgical SEARCH/REPLACE patch ([MemoryPatch]) to a
  /// person's file — small targeted edits without rewriting the
  /// whole file. The index is not rebuilt (summaries are unchanged).
  /// Throws [ArgumentError] for protected slugs and missing files,
  /// [FormatException] for patch errors (the backend returns the
  /// message to the model so it can retry).
  Future<File> patch(String person, String patchText) async {
    final slug = slugify(person);
    if (protectedSlugs.contains(slug)) {
      throw ArgumentError('$slug.md is auto-maintained');
    }
    final file = _fileForSlug(slug);
    if (!await file.exists()) {
      throw ArgumentError('no memory file for "$person"');
    }
    final content = await file.readAsString();
    final updated = MemoryPatch.parse(patchText).applyTo(content);
    await file.writeAsString(updated);
    return file;
  }

  File _fileFor(String person) => _fileForSlug(slugify(person));

  File _fileForSlug(String slug) =>
      File('${dir.path}${Platform.pathSeparator}$slug.md');

  /// Name or file name → safe slug: strips a trailing ".md", then
  /// "Priya Sharma" → "priya-sharma", "me" → "me",
  /// "../../etc" → "etc". Path traversal cannot escape the directory.
  static String slugify(String person) {
    final withoutExtension = person.replaceAll(
      RegExp(r'\.md$', caseSensitive: false),
      '',
    );
    final slug = withoutExtension
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+'), '')
        .replaceAll(RegExp(r'-+$'), '');
    return slug.isEmpty ? 'unknown' : slug;
  }

  /// Rebuilds index.md from the current files. Summaries come from
  /// the model's save calls and are preserved across rebuilds by
  /// parsing the existing index; files without one fall back to
  /// their first markdown heading.
  Future<void> _rebuildIndex({
    String? changedSlug,
    String? changedSummary,
  }) async {
    if (!await dir.exists()) await dir.create(recursive: true);
    final existing = await _parseIndex();
    final buffer =
        StringBuffer()
          ..writeln('# Memory index')
          ..writeln()
          ..writeln(
            'Auto-maintained by the Sky app on every save/delete — '
            'lists what each memory file holds. Load a file with '
            'read_memory_file.',
          )
          ..writeln();
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.md')) continue;
      final name = entity.uri.pathSegments.last;
      if (name == indexFileName) continue;
      final slug = name.substring(0, name.length - '.md'.length);
      if (hiddenSlugs.contains(slug)) continue;
      final summary =
          changedSlug == slug && changedSummary != null
              ? _oneLine(changedSummary)
              : existing[name] ?? await _firstHeading(entity);
      buffer.writeln('- `$name` — $summary');
    }
    await _fileForSlug(_indexSlug).writeAsString(buffer.toString());
  }

  /// Parses the existing index into {fileName: summary}.
  Future<Map<String, String>> _parseIndex() async {
    final file = _fileForSlug(_indexSlug);
    if (!await file.exists()) return {};
    final summaries = <String, String>{};
    for (final line in await file.readAsLines()) {
      final match = RegExp(
        r'^- `([^`]+)` — (.+)$',
      ).firstMatch(line.trim());
      if (match != null) {
        summaries[match.group(1)!] = match.group(2)!.trim();
      }
    }
    return summaries;
  }

  /// The first markdown heading of a file, used as its index
  /// description when the model gave no summary.
  Future<String> _firstHeading(File file) async {
    for (final line in await file.readAsLines()) {
      final trimmed = line.trim();
      if (trimmed.startsWith('#')) {
        final heading = trimmed.replaceFirst(RegExp(r'^#+\s*'), '').trim();
        if (heading.isNotEmpty) return heading;
      }
    }
    return file.uri.pathSegments.last;
  }

  static String _oneLine(String text) => text.split('\n').first.trim();
}

/// One loaded memory file.
class MemoryEntry {
  const MemoryEntry({required this.name, required this.content});

  /// File name, e.g. `me.md`, `priya.md` or `index.md`.
  final String name;

  /// The markdown content.
  final String content;
}
