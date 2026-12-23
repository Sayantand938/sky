/// Versioned, validated archive format for moving Sky's memory
/// (markdown files + JSON trackers under `memory/`) between installs.
///
/// Archive shape (a single JSON string):
/// ```json
/// {
///   "app": "sky",
///   "version": 1,
///   "exportedAt": "<ISO-8601>",
///   "files": { "memory/agents.md": "...", "memory/time_entries.json": "..." }
/// }
/// ```
///
/// **What is included:** every `.md` and `.json` file under
/// `<dataDir>/memory/` — personas, `me.md`, the journal entries JSON,
/// all trackers, and Sky's private notebook. Settings
/// (`sky_settings.json`, which holds the API key) and `sessions/` are
/// NOT under `memory/` and are never part of an archive.
///
/// **Import semantics:** files present in the archive REPLACE their
/// counterparts on disk; files not in the archive are left untouched.
/// Every path is validated before anything is written — a rejected
/// archive throws and writes nothing.
library;

import 'dart:convert';
import 'dart:io';

const skyDataArchiveApp = 'sky';
const skyDataArchiveVersion = 1;

/// Reads every `.md`/`.json` file under `<dataDir>/memory/` and
/// returns the archive as a JSON string.
Future<String> exportSkyData(Directory dataDir) async {
  final memoryDir = Directory('${dataDir.path}/memory');
  final files = <String, String>{};
  if (await memoryDir.exists()) {
    final entries = await memoryDir.list(recursive: true).toList();
    for (final entry in entries) {
      if (entry is! File) continue;
      final relative = _relativeTo(memoryDir, entry);
      if (!relative.endsWith('.md') && !relative.endsWith('.json')) continue;
      files['memory/$relative'] = await entry.readAsString();
    }
  }
  final archive = <String, Object?>{
    'app': skyDataArchiveApp,
    'version': skyDataArchiveVersion,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'files': files,
  };
  return jsonEncode(archive);
}

/// Validates [archiveJson] and writes its files under
/// `<dataDir>/memory/`. Returns the number of files written.
///
/// Throws [FormatException] for malformed JSON or a wrong
/// app/version, [ArgumentError] for any unsafe path. Nothing is
/// written when validation fails.
Future<int> importSkyData(Directory dataDir, String archiveJson) async {
  final Object? decoded;
  try {
    decoded = jsonDecode(archiveJson);
  } on FormatException catch (e) {
    throw FormatException('Not valid JSON: ${e.message}');
  }
  if (decoded is! Map) {
    throw const FormatException('Archive must be a JSON object.');
  }
  if (decoded['app'] != skyDataArchiveApp) {
    throw FormatException(
      'Not a Sky archive (app must be "$skyDataArchiveApp").',
    );
  }
  if (decoded['version'] != skyDataArchiveVersion) {
    throw FormatException(
      'Unsupported archive version ${decoded['version']} '
      '(this build reads version $skyDataArchiveVersion).',
    );
  }
  final rawFiles = decoded['files'];
  if (rawFiles is! Map) {
    throw const FormatException('Archive has no "files" object.');
  }

  // Validate ALL paths before writing anything.
  final validated = <String, String>{};
  for (final entry in rawFiles.entries) {
    final key = entry.key;
    final value = entry.value;
    if (key is! String || value is! String) {
      throw const FormatException('Archive file entries must be strings.');
    }
    _validateArchivePath(key);
    validated[key] = value;
  }

  var written = 0;
  for (final entry in validated.entries) {
    final file = File('${dataDir.path}/${entry.key}');
    await file.parent.create(recursive: true);
    await file.writeAsString(entry.value);
    written++;
  }
  return written;
}

/// Archive keys are posix-style relative paths rooted at `memory/`.
void _validateArchivePath(String key) {
  if (key.startsWith('/') || key.contains('..')) {
    throw ArgumentError('Unsafe archive path: "$key"');
  }
  if (!key.startsWith('memory/')) {
    throw ArgumentError(
      'Archive path must live under memory/: "$key"',
    );
  }
  if (!key.endsWith('.md') && !key.endsWith('.json')) {
    throw ArgumentError(
      'Only .md and .json files can be imported: "$key"',
    );
  }
}

/// Path of [file] relative to [dir], using `/` separators so archives
/// are portable across platforms.
String _relativeTo(Directory dir, File file) {
  final dirPath = dir.path.endsWith('/')
      ? dir.path.substring(0, dir.path.length - 1)
      : dir.path;
  var path = file.path;
  if (path.startsWith('$dirPath/')) {
    path = path.substring(dirPath.length + 1);
  }
  return path.replaceAll(Platform.pathSeparator, '/');
}
