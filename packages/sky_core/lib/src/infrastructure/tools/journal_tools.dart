// Journal tools — execution for the JSON
// journal (add/read/search/list/update/delete entries).

import '../../domain/periods.dart';
import '../journal_store.dart';
import 'tool_args.dart';
export 'journal_tool_schemas.dart';

/// Executes one journal tool call. Returns null when [name]
/// is not a journal tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeJournalTool(
  String name,
  Map<String, dynamic> args,
  JournalStore? store) async {
  switch (name) {
    case 'add_journal_entry':
      if (store == null) return 'Error: journal is not configured';
      final text = args['text'];
      if (text is! String || text.trim().isEmpty) {
        return 'Error: text is required';
      }
      final author = args['author'];
      if (author is! String) {
        return 'Error: author is required ("sky" or "me")';
      }
      final day = journalDay(args['date']);
      if (day == null) return 'Error: date must be YYYY-MM-DD';
      final tags = (args['tags'] as List? ?? [])
          .whereType<String>()
          .toList();
      final entry = await store.addEntry(
        day,
        author,
        text,
        tags: tags,
      );
      return 'Added journal entry #${entry.id} to ${entry.date}';

    case 'search_journal':
      if (store == null) return 'Error: journal is not configured';
      final query = args['query'];
      if (query != null && query is! String) {
        return 'Error: query must be a string';
      }
      final author = args['author'];
      if (author != null &&
          author != JournalStore.authorSky &&
          author != JournalStore.authorMe) {
        return 'Error: author must be "sky" or "me"';
      }
      final from = args['from'];
      final to = args['to'];
      if (from != null &&
          (from is! String ||
              Periods.parseDayKey(from) == null)) {
        return 'Error: from must be YYYY-MM-DD';
      }
      if (to != null &&
          (to is! String || Periods.parseDayKey(to) == null)) {
        return 'Error: to must be YYYY-MM-DD';
      }
      final tags = (args['tags'] as List? ?? [])
          .whereType<String>()
          .toList();
      final matches = await store.search(
        query: query as String?,
        tags: tags,
        author: author as String?,
        from: from as String?,
        to: to as String?,
      );
      if (matches.isEmpty) return 'No matching journal entries.';
      final lines = matches.map((e) {
        final who = e.author == JournalStore.authorSky
            ? 'Sky'
            : 'Me';
        final tagText = e.tags.isEmpty
            ? ''
            : ' tags: ${e.tags.join(', ')}';
        return '${e.date} ${e.time} [$who]$tagText — ${e.text}';
      });
      final output = lines.join('\n');
      const cap = 4000;
      return output.length > cap
          ? '${output.substring(0, cap)}\n... (truncated)'
          : output;

    case 'read_journal':
      if (store == null) return 'Error: journal is not configured';
      final day = journalDay(args['date']);
      if (day == null) return 'Error: date must be YYYY-MM-DD';
      final content = await store.readDay(day);
      return content ??
          'No journal entries for ${Periods.dayKey(day)}';

    case 'list_journal_days':
      if (store == null) return 'Error: journal is not configured';
      final days = await store.listDays();
      if (days.isEmpty) return 'No journal entries yet.';
      return days
          .map(
            (d) =>
                '${d.day}: ${d.preview}'
                '${d.authors.isEmpty ? '' : ' [by ${d.authors.join(', ')}]'}',
          )
          .join('\n');

    case 'update_journal_entry':
      if (store == null) return 'Error: journal is not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final text = args['text'];
      if (text != null && (text is! String || text.trim().isEmpty)) {
        return 'Error: text must be a non-empty string';
      }
      final dateRaw = args['date'];
      final date = dateRaw == null ? null : dateArg(dateRaw);
      if (dateRaw != null && date == null) {
        return 'Error: date must be YYYY-MM-DD';
      }
      final time = args['time'];
      if (time != null &&
          (time is! String ||
              !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time))) {
        return 'Error: time must be HH:MM (00:00-23:59)';
      }
      final author = args['author'];
      if (author != null &&
          (author is! String ||
              (author != JournalStore.authorSky &&
                  author != JournalStore.authorMe))) {
        return 'Error: author must be "sky" or "me"';
      }
      final tagsRaw = args['tags'];
      final tags =
          tagsRaw is List ? tagsRaw.whereType<String>().toList() : null;
      final ok = await store.update(
        id,
        date: date == null ? null : Periods.dayKey(date),
        time: time as String?,
        author: author as String?,
        text: text as String?,
        tags: tags,
      );
      return ok
          ? 'Updated journal entry #$id'
          : 'Error: no journal entry #$id';

    case 'delete_journal_entry':
      if (store == null) return 'Error: journal is not configured';
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final ok = await store.delete(id);
      return ok
          ? 'Deleted journal entry #$id'
          : 'Error: no journal entry #$id';

    default:
      return null;
  }
}
