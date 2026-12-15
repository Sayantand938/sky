import 'dart:convert';
import 'dart:io';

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

const String _defaultBaseUrl =
    'https://opencode.ai/inference/go/openai/v1';
const String _defaultGraderModel = 'deepseek-v4.1-flash';

Future<String> _localKey() async {
  for (final name in ['OPENCODE_API_KEY', 'OPENCODE_GO_API_KEY']) {
    final value = Platform.environment[name]?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  final result = await Process.run('opencode', const ['auth', 'export']);
  if (result.exitCode == 0 && result.stdout is String) {
    final decoded = jsonDecode(result.stdout as String);
    if (decoded is List) {
      for (final entry in decoded) {
        if (entry is! Map) continue;
        if (entry['integrationID'] != 'opencode') continue;
        if (entry['active'] == false) continue;
        final value = entry['value'];
        if (value is! Map) continue;
        final access = value['access'];
        if (access is String && access.isNotEmpty) return access;
      }
    }
  }
  throw StateError('No OpenCode API key available for the independent grader.');
}

String _graderPrompt(Map<String, Object?> row) {
  final query = (row['query'] ?? '').toString();
  final answer = (row['answer'] ?? '').toString();
  final required = <Object?>[];
  final rawChecks = row['checks'];
  if (rawChecks is List) {
    for (final raw in rawChecks) {
      if (raw is Map) {
        required.add({
          'label': raw['label'],
          if (raw['variants'] is List) 'accepted_phrasings': raw['variants'],
        });
      }
    }
  }
  final mustNot = row['must_not'];
  return [
    'You are an independent grader for an AI assistant benchmark.',
    'Judge only whether ANSWER correctly answers QUERY against the rubric below.',
    'Rules:',
    '- Each required check lists accepted_phrasings; those are alternatives — satisfy any one of them.',
    '- Every required rubric check must be substantively satisfied.',
    '- Accept semantic equivalents and different Markdown/table/currency/number formatting.',
    '- Additional accurate details are fine; do not fail an answer for extra true facts unless they contradict a required fact or violate must_not.',
    '- Do not invent additional requirements beyond the provided checks and query.',
    '- Numbers, counts, dates, names, and conclusions must be factually right; wrong values fail.',
    '- ANSWER must not contain anything forbidden by must_not.',
    '- Errors or missing answers are incorrect.',
    'Return only a JSON object with this exact shape: '
        '{"correct": true or false, "reason": "short explanation"}.',
    '',
    'QUERY:',
    query,
    '',
    'REQUIRED CHECKS (all must be satisfied):',
    jsonEncode(required),
    '',
    'MUST NOT:',
    jsonEncode(mustNot ?? const []),
    '',
    'ANSWER:',
    answer,
  ].join('\n');
}

String _extractJson(String text) {
  var trimmed = text.trim();
  if (trimmed.startsWith('```')) {
    trimmed = trimmed.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
    trimmed = trimmed.replaceFirst(RegExp(r'\s*```$'), '');
  }
  final start = trimmed.indexOf('{');
  final end = trimmed.lastIndexOf('}');
  if (start >= 0 && end > start) trimmed = trimmed.substring(start, end + 1);
  return trimmed;
}

class _GraderClient {
  _GraderClient({
    required this.baseUrl,
    required this.key,
    required this.model,
    required this.client,
  });

  final String baseUrl;
  final String key;
  final String model;
  final HttpClient client;

  Future<Map<String, Object?>> grade(Map<String, Object?> row) async {
    final prompt = _graderPrompt(row);
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final uri = Uri.parse('$baseUrl/chat/completions');
        final request = await client.postUrl(uri);
        request.headers
          ..set('authorization', 'Bearer $key')
          ..set('content-type', 'application/json')
          ..set('accept', 'application/json')
          ..set('x-opencode-session', 'sky-bench-grader');
        request.add(utf8.encode(jsonEncode({
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
          'stream': false,
        })));
        final response = await request.close().timeout(
              const Duration(seconds: 120),
            );
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw StateError('HTTP ${response.statusCode}: ${body.substring(0, body.length > 300 ? 300 : body.length)}');
        }
        final decoded = jsonDecode(body);
        if (decoded is! Map) throw StateError('Invalid response JSON.');
        final choices = decoded['choices'];
        if (choices is! List || choices.isEmpty) {
          throw StateError('No choices in grader response.');
        }
        final message = (choices.first as Map)['message'];
        if (message is! Map) throw StateError('No message in grader response.');
        final content = (message['content'] ?? '').toString();
        final parsed = jsonDecode(_extractJson(content));
        if (parsed is! Map || parsed['correct'] is! bool) {
          throw StateError('Grader did not return a boolean correct value.');
        }
        return {
          'model': model,
          'correct': parsed['correct'] as bool,
          'reason': (parsed['reason'] ?? '').toString(),
          'attempts': attempt + 1,
        };
      } on Object catch (error) {
        lastError = error;
      }
    }
    return {
      'model': model,
      'correct': null,
      'reason': 'Grader failed: $lastError',
      'attempts': 2,
    };
  }
}

Future<void> main(List<String> argv) async {
  final args = _args(argv);
  final inPath = args['in'] ?? args['results'];
  final outPath = args['out'];
  if (inPath == null || outPath == null) {
    stderr.writeln(
      'usage: dart run tool/grade.dart --in results.json --out graded.json '
      '[--model deepseek-v4.1-flash] [--base-url ...] [--concurrency 4]',
    );
    exit(2);
  }
  final raw = jsonDecode(await File(inPath).readAsString());
  if (raw is! Map) {
    stderr.writeln('Input results file must be a JSON object.');
    exit(2);
  }
  final results = (raw['results'] as List? ?? const [])
      .whereType<Map>()
      .map((e) => Map<String, Object?>.from(e))
      .toList();
  final model = args['model'] ?? _defaultGraderModel;
  final baseUrl = (args['base-url'] ?? _defaultBaseUrl)
      .replaceFirst(RegExp(r'/+$'), '');
  final concurrency =
      int.tryParse(args['concurrency'] ?? '')?.clamp(1, 16) ?? 4;
  final key = await _localKey();
  final client = HttpClient()
    ..idleTimeout = const Duration(seconds: 30)
    ..connectionTimeout = const Duration(seconds: 15);
  final grader = _GraderClient(
    baseUrl: baseUrl,
    key: key,
    model: model,
    client: client,
  );

  var next = 0;
  var passed = 0;
  var parsed = 0;
  var completed = 0;
  Future<void> worker() async {
    while (true) {
      final index = next++;
      if (index >= results.length) return;
      final row = results[index];
      if (row['completed'] == true) completed++;
      Map<String, Object?> grade;
      if (row['error'] != null ||
          row['completed'] == false ||
          (row['answer'] ?? '').toString().trim().isEmpty) {
        grade = {
          'model': model,
          'correct': false,
          'reason': 'No completed answer (engine error or empty reply).',
          'attempts': 0,
        };
      } else {
        grade = await grader.grade(row);
      }
      row['independent_grade'] = grade;
      if (grade['correct'] is bool) {
        parsed++;
        if (grade['correct'] == true) passed++;
      }
      stdout.writeln(
        '${row['id']} independent=${grade['correct']} '
        'reason=${(grade['reason'] ?? '').toString().replaceAll('\n', ' ')}',
      );
    }
  }

  try {
    await Future.wait([
      for (var i = 0; i < concurrency; i++) worker(),
    ]);
  } finally {
    client.close(force: true);
  }

  final total = results.length;
  final output = <String, Object?>{
    ...raw,
    'grader_model': model,
    'total': total,
    'completed': completed,
    'failed': total - completed,
    'completion_rate': total == 0 ? null : completed / total,
    'graded': parsed,
    'passed': passed,
    'accuracy': parsed == 0 ? null : passed / parsed,
    'accuracy_on_completed': completed == 0 ? null : passed / completed,
    'results': results,
  };
  await File(outPath).writeAsString(
    const JsonEncoder.withIndent('  ').convert(output),
  );
  stdout.writeln(
    'GRADED model=$model total=$total completed=$completed '
    'passed=$passed accuracy_on_completed=${output['accuracy_on_completed']} '
    'out=$outPath',
  );
}
