// System-prompt assembly — see buildSystemPrompt below. The fixed
// prose lives in prompt_texts.dart.

import '../domain/context_compactor.dart';
import '../domain/periods.dart';
import 'finance_entry_store.dart';
import 'goal_store.dart';
import 'journal_store.dart';
import 'memory_store.dart';
import 'notebook_store.dart';
import 'prompt_texts.dart';
import 'report_store.dart';
import 'task_store.dart';
import 'time_entry_store.dart';
import 'tools/task_tools.dart';

/// Builds the full system prompt: the app persona plus the
/// agent-mode instructions and every configured store's context
/// (memory files with a per-turn token cap, open tasks, today's
/// journal).
Future<String> buildSystemPrompt({
  required String systemPrompt,
  MemoryStore? memory,
  TaskStore? tasks,
  JournalStore? journal,
  NotebookStore? notebook,
  TimeEntryStore? timeEntries,
  FinanceEntryStore? financeEntries,
  GoalStore? goals,
  ReportStore? reports,
  int memoryFileCapTokens = defaultMemoryFileCapTokens,
}) async {
  final buffer = StringBuffer(systemPrompt);
  final store = memory;
  final taskStore = tasks;
  final journalStore = journal;
  final notebookStore = notebook;
  final timeStore = timeEntries;
  final financeStore = financeEntries;
  final goalStore = goals;
  final reportStore = reports;
  if (store == null &&
      taskStore == null &&
      journalStore == null &&
      notebookStore == null &&
      timeStore == null &&
      financeStore == null &&
      goalStore == null &&
      reportStore == null) {
    return buffer.toString();
  }

  buffer.write(agentModePreamble(DateTime.now()));
  if (store != null) {
    final entries = await store.loadAll();
    buffer.write(memoryProse);
    if (entries.isEmpty) {
      buffer.write('\n(No memory files yet.)\n');
    } else {
      // Cap the memory injection per turn (context_compactor
      // budget): index.md always loads in full; other files share
      // the remaining budget smallest-first, so small files load
      // whole and oversized ones truncate with a read_memory_file
      // pointer, which she uses on demand.
      final ordered = [
        ...entries.where((e) => e.name == MemoryStore.indexFileName),
        ...entries
            .where((e) => e.name != MemoryStore.indexFileName)
            .toList()
          ..sort(
            (a, b) => a.content.length.compareTo(b.content.length),
          ),
      ];
      var remaining = memoryFileCapTokens;
      for (final entry in ordered) {
        final isIndex = entry.name == MemoryStore.indexFileName;
        final cost = estimateTextTokens(entry.content);
        if (isIndex || cost <= remaining) {
          buffer.write('\n## ${entry.name}\n${entry.content}\n');
          if (!isIndex) remaining -= cost;
        } else if (remaining > 500) {
          final keepChars =
              (remaining * charsPerToken).clamp(0, entry.content.length);
          buffer.write(
            '\n## ${entry.name}\n'
            '${entry.content.substring(0, keepChars)}\n'
            '[... truncated to save context — read the full file '
            'with read_memory_file(${entry.name}) ...]\n',
          );
          remaining = 0;
        } else {
          buffer.write(
            '\n## ${entry.name}\n'
            '[Not loaded to save context — read it with '
            'read_memory_file(${entry.name}).]\n',
          );
        }
      }
    }
  }
  if (taskStore != null) {
    final open = (await taskStore.loadAll())
        .where((t) => !t.done)
        .toList();
    buffer.write(tasksProse);
    if (open.isEmpty) {
      buffer.write('\n(No open tasks right now.)\n');
    } else {
      final now = DateTime.now();
      buffer.write('\nOpen tasks:\n');
      for (final t in open) {
        buffer.write(
          '#${t.id} ${formatTask(t, now: now)}\n',
        );
      }
    }
  }
  if (journalStore != null) {
    final now = DateTime.now();
    final today = await journalStore.readDay(now);
    buffer.write(journalProse(now));
    if (today != null) {
      buffer.write('\n## Today (${Periods.dayKey(now)})\n$today\n');
    }
  }
  if (notebookStore != null) {
    buffer.write(notebookProse);
  }
  if (timeStore != null) {
    buffer.write(timeProse);
  }
  if (financeStore != null) {
    buffer.write(financeProse);
  }
  if (goalStore != null) {
    buffer.write(goalsProse);
  }
  if (reportStore != null) {
    buffer.write(reportsProse);
  }
  return buffer.toString();
}
