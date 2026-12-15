import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/application/context_snapshot_service.dart';
import 'package:sky_server/src/application/pending_action_parker.dart';
import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/calculator_tool.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';

Map<String, String> _args(List<String> argv) {
  final result = <String, String>{};
  for (var i = 0; i < argv.length; i++) {
    if (!argv[i].startsWith('--')) continue;
    final key = argv[i].substring(2);
    if (i + 1 < argv.length && !argv[i + 1].startsWith('--')) {
      result[key] = argv[++i];
    } else {
      result[key] = 'true';
    }
  }
  return result;
}

String _norm(String value) => value
    .toLowerCase()
    .replaceAll(',', '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

int? _intValue(String? raw) {
  if (raw == null || raw == '?') return null;
  return int.tryParse(raw);
}

Map<String, Object?> _parseLogs(List<String> logs) {
  final replyLine = logs.where((l) => l.startsWith('reply ')).lastOrNull;
  final stats = <String, Object?>{
    'calls': null,
    'rounds': null,
    'tools': null,
    'exhausted': null,
    'total_ms': null,
    'prompt': null,
    'cached': null,
    'completion': null,
    'reasoning': null,
    'ttft_ms': null,
  };
  if (replyLine != null) {
    String? field(String name) =>
        RegExp('$name=(\\S+)').firstMatch(replyLine)?.group(1);
    stats['calls'] = _intValue(field('calls'));
    stats['rounds'] = _intValue(field('rounds'));
    stats['tools'] = _intValue(field('tools'));
    final exhausted = field('exhausted');
    stats['exhausted'] = exhausted == null ? null : exhausted == 'true';
    stats['total_ms'] = _intValue(field('total_ms'));
    stats['prompt'] = _intValue(field('prompt'));
    stats['cached'] = _intValue(field('cached'));
    stats['completion'] = _intValue(field('completion'));
    stats['reasoning'] = _intValue(field('reasoning'));
    stats['ttft_ms'] = _intValue(field('ttft_ms'));
  }
  return {
    'stats': stats,
    'snapshot_error': logs.contains('snapshot=error'),
    'logs': logs,
  };
}

Map<String, Object?> _grade(
  String answer,
  Object? rawChecks,
  Object? rawMustNot,
) {
  final normalized = _norm(answer);
  final checks = <Map<String, Object?>>[];
  if (rawChecks is List) {
    for (final rawCheck in rawChecks) {
      List<String> variants;
      String label;
      if (rawCheck is String) {
        variants = [rawCheck];
        label = rawCheck;
      } else if (rawCheck is Map) {
        final any = rawCheck['anyOf'] ?? rawCheck['values'];
        if (any is List) {
          variants = any.map((e) => e.toString()).toList();
        } else if (rawCheck['value'] != null) {
          variants = [rawCheck['value'].toString()];
        } else {
          variants = [rawCheck.toString()];
        }
        label = (rawCheck['label'] ?? variants.join(' | ')).toString();
      } else {
        continue;
      }
      final normalizedVariants = variants.map(_norm).toList();
      final passed = normalizedVariants.any(
        (variant) => variant.isEmpty || normalized.contains(variant),
      );
      checks.add({
        'label': label,
        'passed': passed,
        'variants': variants,
      });
    }
  }
  final mustNot = <String>[];
  if (rawMustNot is List) {
    mustNot.addAll(rawMustNot.map((e) => e.toString()));
  }
  final forbiddenFound =
      mustNot.where((v) => normalized.contains(_norm(v))).toList();
  final bool? correct;
  if (checks.isEmpty && mustNot.isEmpty) {
    correct = null;
  } else {
    correct = checks.every((check) => check['passed'] == true) &&
        forbiddenFound.isEmpty;
  }
  return {
    'checks': checks,
    'must_not': mustNot,
    'forbidden_found': forbiddenFound,
    'correct': correct,
  };
}

void _ignoreDelta(String _) {}

Future<void> main(List<String> argv) async {
  final args = _args(argv);
  final queriesPath = args['queries'];
  final outPath = args['out'];
  final dbPath = args['db'];
  final docsPath = args['docs'];
  if (queriesPath == null ||
      outPath == null ||
      dbPath == null ||
      docsPath == null) {
    stderr.writeln(
      'usage: dart run tool/bench.dart --queries q.json --out r.json '
      '--db sky.db --docs documents',
    );
    exit(2);
  }
  final rawQueries = jsonDecode(await File(queriesPath).readAsString()) as List;
  final queries = rawQueries
      .whereType<Map>()
      .map((e) => Map<String, Object?>.from(e))
      .toList();
  final db = AppDatabase.file(File(dbPath));
  final sessions = DriftSessionRepository(db);
  final transactions = DriftTransactionRepository(db);
  final documentTools = DocumentTools(root: docsPath);
  final sessionTools = SessionTools(sessions);
  final financeTools = FinanceTools(transactions);
  final queryTools = DatabaseQueryTools(path: dbPath);
  final tools = [
    ...financeTools.tools,
    ...sessionTools.tools,
    ...documentTools.tools,
    ...queryTools.tools,
    const CalculatorTool(),
  ];
  final snapshotService = ContextSnapshotService(
    sessions,
    transactions,
    documentTools,
  );
  final logs = <String>[];
  final engine = OpenCodeGoReplyEngine(
    baseUrl: args['base-url'],
    tools: tools,
    schemaSummary: queryTools.schemaSummary(),
    snapshot: snapshotService.build,
    actionParker: PendingActionParker(
      transactions: transactions,
      sessions: sessions,
    ),
    log: logs.add,
  );
  final results = <Map<String, Object?>>[];
  var passed = 0;
  var passedCompleted = 0;
  var graded = 0;
  var gradedCompleted = 0;
  var completedCount = 0;
  try {
    for (final item in queries) {
      final id = (item['id'] ?? queries.indexOf(item)).toString();
      final query = (item['query'] ?? '').toString();
      logs.clear();
      final watch = Stopwatch()..start();
      String answer = '';
      String? error;
      try {
        final reply = await engine.replyTo(
          [
            ChatMessage(
              id: 'bench-$id-${DateTime.now().microsecondsSinceEpoch}',
              role: MessageRole.user,
              text: query,
              createdAt: DateTime.now().toUtc(),
            ),
          ],
          sink: const ReplySink(onDelta: _ignoreDelta),
        );
        answer = reply.text;
      } on Object catch (caught) {
        error = caught.toString();
      }
      watch.stop();
      final completed = error == null && answer.trim().isNotEmpty;
      if (completed) completedCount++;
      final grade = _grade(answer, item['checks'], item['mustNot']);
      final logInfo = _parseLogs(List<String>.of(logs));
      final correct = grade['correct'] as bool?;
      if (correct != null) {
        graded++;
        if (completed) gradedCompleted++;
        if (correct) {
          passed++;
          if (completed) passedCompleted++;
        }
      }
      final row = <String, Object?>{
        ...item,
        'id': id,
        'answer': answer,
        'error': error,
        'completed': completed,
        'elapsed_ms': watch.elapsedMilliseconds,
        ...grade,
        ...logInfo,
      };
      results.add(row);
      stdout.writeln(
        '$id completed=$completed correct=${correct ?? 'manual'} '
        'prompt=${(logInfo['stats'] as Map)['prompt']} '
        'calls=${(logInfo['stats'] as Map)['calls']} '
        'err=${error != null}',
      );
    }
  } finally {
    await engine.close();
    await db.close();
  }
  final promptValues = results
      .map((r) => (r['stats'] as Map)['prompt'] as int?)
      .whereType<int>()
      .toList();
  final cachedValues = results
      .map((r) => (r['stats'] as Map)['cached'] as int?)
      .whereType<int>()
      .toList();
  final callValues = results
      .map((r) => (r['stats'] as Map)['calls'] as int?)
      .whereType<int>()
      .toList();
  final toolValues = results
      .map((r) => (r['stats'] as Map)['tools'] as int?)
      .whereType<int>()
      .toList();
  double? average(List<int> values) => values.isEmpty
      ? null
      : values.fold<int>(0, (a, b) => a + b) / values.length;
  final promptTotal = promptValues.fold<int>(0, (a, b) => a + b);
  final cachedTotal = cachedValues.fold<int>(0, (a, b) => a + b);
  final output = <String, Object?>{
    'domain': args['domain'],
    'total': results.length,
    'completed': completedCount,
    'failed': results.length - completedCount,
    'completion_rate': results.isEmpty
        ? null
        : completedCount / results.length,
    'graded': graded,
    'passed': passed,
    'accuracy': graded == 0 ? null : passed / graded,
    'graded_completed': gradedCompleted,
    'passed_completed': passedCompleted,
    'accuracy_on_completed': gradedCompleted == 0
        ? null
        : passedCompleted / gradedCompleted,
    'prompt_total': promptTotal,
    'prompt_avg': average(promptValues),
    'prompt_min': promptValues.isEmpty
        ? null
        : promptValues.reduce((a, b) => a < b ? a : b),
    'prompt_max': promptValues.isEmpty
        ? null
        : promptValues.reduce((a, b) => a > b ? a : b),
    'cached_total': cachedTotal,
    'cache_hit_ratio': promptTotal == 0 ? null : cachedTotal / promptTotal,
    'calls_avg': average(callValues),
    'tools_avg': average(toolValues),
    'results': results,
  };
  await File(outPath).writeAsString(
    const JsonEncoder.withIndent('  ').convert(output),
  );
  stdout.writeln(
    'DONE total=${results.length} completed=$completedCount '
    'completion_rate=${output['completion_rate']} graded=$graded '
    'passed=$passed accuracy=${output['accuracy']} '
    'accuracy_on_completed=${output['accuracy_on_completed']} '
    'prompt_avg=${output['prompt_avg']} out=$outPath',
  );
}
