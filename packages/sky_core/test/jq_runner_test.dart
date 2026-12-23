import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late File file;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('jq_runner_test');
    file = File('${temp.path}/time_entries.json');
    await file.writeAsString('{"entries": []}');
  });

  tearDown(() async => temp.delete(recursive: true));

  JqRunner runnerWith(
    JqProcessRunner runner, {
    Duration timeout = const Duration(seconds: 1),
  }) => JqRunner(runner: runner, timeout: timeout);

  test('returns stdout on success', () async {
    final runner = runnerWith((executable, arguments) async {
      expect(executable, 'jq');
      expect(arguments, ['.entries', file.path]);
      return const JqProcessResult(
        exitCode: 0,
        stdout: '[]\n',
        stderr: '',
      );
    });

    final result = await runner.run('.entries', file);
    expect(result.output, '[]\n');
    expect(result.error, isNull);
  });

  test('returns stderr when jq exits non-zero', () async {
    final runner = runnerWith(
      (executable, arguments) async => const JqProcessResult(
        exitCode: 2,
        stdout: '',
        stderr: 'jq: error: bad filter',
      ),
    );

    final result = await runner.run('???', file);
    expect(result.error, 'jq: error: bad filter');
    expect(result.output, isNull);
  });

  test('missing data file errors without spawning', () async {
    var spawned = false;
    final runner = runnerWith((executable, arguments) async {
      spawned = true;
      return const JqProcessResult(exitCode: 0, stdout: '', stderr: '');
    });

    final result = await runner.run(
      '.',
      File('${temp.path}/nope.json'),
    );
    expect(result.error, 'no data in that file yet');
    expect(spawned, isFalse);
  });

  test('a missing jq binary becomes a readable error', () async {
    final runner = runnerWith((executable, arguments) async {
      throw ProcessException('jq', ['.']);
    });

    final result = await runner.run('.', file);
    expect(result.error, contains('jq is not available'));
  });

  test('a hung jq run times out', () async {
    final never = Completer<JqProcessResult>();
    final runner = runnerWith(
      (executable, arguments) => never.future,
      timeout: const Duration(milliseconds: 50),
    );

    final result = await runner.run('.', file);
    expect(result.error, 'jq timed out');
  });
}
