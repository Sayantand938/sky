// Legacy day-wise markdown import — one-time migration into
// entries.json. Kept out of journal_store.dart so the store stays
// focused on the JSON format; the store calls migrateLegacyDays on
// first load.

import 'dart:io';

import '../domain/periods.dart';
import 'journal_store.dart';

/// One-time import of legacy day-wise markdown files into
/// `entries.json`. Runs on first load when the JSON file does not
/// exist yet; the markdown files are left in place (inert — the
/// memory injection only scans the top-level memory directory).
/// [write] persists the assembled entries map (the store's writer).
Future<void> migrateLegacyDays({
  required Directory dir,
  required File file,
  required Future<void> Function(Map<String, dynamic> raw) write,
}) async {
if (await file.exists()) return;
if (!await dir.exists()) return;
final byDay = <String, List<Map<String, dynamic>>>{};
await for (final entity in dir.list()) {
  if (entity is! File) continue;
  final name = entity.uri.pathSegments.last;
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}\.md$').hasMatch(name)) continue;
  final key = name.substring(0, name.length - '.md'.length);
  if (Periods.parseDayKey(key) == null) continue;
  byDay[key] = parseLegacyDay(key, await entity.readAsLines());
}
final entries = <Map<String, dynamic>>[];
var nextId = 1;
for (final key in byDay.keys.toList()..sort()) {
  for (final e in byDay[key]!) {
    entries.add({'id': nextId++, ...e});
  }
}
if (entries.isEmpty) return;
await write({'nextId': nextId, 'entries': entries});
  
}

/// Parses one legacy day file into entry maps (without ids).
/// Entry headings look like `### 14:32 - Sky`; the body runs until
/// the next heading. Lines before the first heading (the file
/// header) are ignored.
List<Map<String, dynamic>> parseLegacyDay(
  String key,
  List<String> lines,
) {
final entries = <Map<String, dynamic>>[];
String? time;
String? author;
var body = <String>[];
void flush() {
  if (time == null) return;
  final text = body.join('\n').trim();
  if (text.isNotEmpty) {
    entries.add({
      'date': key,
      'time': time,
      'author': author,
      'text': text,
      'tags': <String>[],
      'createdAt': DateTime.now().toIso8601String(),
    });
  }
  body = [];
}

for (final line in lines) {
  final match = RegExp(
    r'^### (\d{2}:\d{2}) - (.+)$',
  ).firstMatch(line.trim());
  if (match != null) {
    flush();
    time = match.group(1);
    final who = match.group(2)!.trim().toLowerCase();
    author = who == 'me' ? JournalStore.authorMe : JournalStore.authorSky;
  } else if (time != null) {
    body.add(line);
  }
}
flush();
return entries;
  
}
