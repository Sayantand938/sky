import 'dart:ffi';
import 'dart:io';

import 'package:sky_core/sky_core_infra.dart';
import 'package:test/test.dart';

/// FFI jq runner tests — exercise the real bundled library
/// (scripts/jqffi/prebuilt/libjqffi-linux-x64.so, built by
/// scripts/jqffi/build.sh). Skipped when the prebuilt .so is absent
/// or not loadable on this host (e.g. fresh clone on a non-x64-linux
/// host, or a glibc older than the one the prebuilt was built
/// against — rebuild with scripts/jqffi/build.sh linux there).
void main() {
  final libPath =
      '../../scripts/jqffi/prebuilt/libjqffi-linux-x64.so';
  var libAvailable = File(libPath).existsSync();
  if (libAvailable) {
    try {
      DynamicLibrary.open(libPath);
    } catch (_) {
      libAvailable = false;
    }
  }

  group('ffi jq runner', skip: libAvailable ? false : 'prebuilt libjqffi not loadable on this host', () {
    late Directory temp;
    late FfiJqRunner runner;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('jq_ffi_test');
      runner = FfiJqRunner(libraryPath: libPath);
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    Future<File> jsonFile(String content) async {
      final f = File('${temp.path}/data.json');
      await f.writeAsString(content);
      return f;
    }

    test('runs a filter over a JSON file', () async {
      final f = await jsonFile('[{"name":"a"},{"name":"b"}]');
      final result = await runner.run('.[] | .name', f);
      expect(result.error, isNull);
      expect(result.output, contains('"a"'));
      expect(result.output, contains('"b"'));
    });

    test('regex works (oniguruma statically linked)', () async {
      final f = await jsonFile('"abc"');
      final result = await runner.run('test("^a")', f);
      expect(result.error, isNull);
      expect(result.output, contains('true'));
    });

    test('complex aggregation over finance-like data', () async {
      final f = await jsonFile('''
        [
          {"type":"expense","amount":100,"category":"food"},
          {"type":"expense","amount":50,"category":"food"},
          {"type":"expense","amount":30,"category":"fun"},
          {"type":"income","amount":1000,"category":"salary"}
        ]
      ''');
      final result = await runner.run(
        '[.[] | select(.type == "expense")] '
        '| group_by(.category) '
        '| map({category: .[0].category, total: map(.amount) | add})',
        f,
      );
      expect(result.error, isNull);
      expect(result.output, contains('"food"'));
      expect(result.output, contains('150'));
      expect(result.output, contains('"fun"'));
      expect(result.output, contains('30'));
    });

    test('compile error surfaces as a readable message', () async {
      final f = await jsonFile('{}');
      final result = await runner.run('.foo |', f);
      expect(result.output, isNull);
      expect(result.error, contains('error'));
    });

    test('runtime error surfaces as a readable message', () async {
      final f = await jsonFile('{}');
      final result = await runner.run('error("boom")', f);
      expect(result.output, isNull);
      expect(result.error, contains('boom'));
    });

    test('missing file reports no data', () async {
      final result = await runner.run(
        '.',
        File('${temp.path}/nope.json'),
      );
      expect(result.error, 'no data in that file yet');
    });

    test('unloadable library reports a readable error', () async {
      final bad = FfiJqRunner(libraryPath: '${temp.path}/nope.so');
      final f = await jsonFile('{}');
      final result = await bad.run('.', f);
      expect(result.output, isNull);
      expect(result.error, contains('not loadable'));
    });

    // NOTE: no automated runaway-filter test. Verified manually:
    // 'def f: f; f' loops forever in constant stack (jq's VM does
    // tail calls), the timeout fires and 'jq timed out' reaches the
    // caller — but isolate.kill() cannot interrupt a thread inside
    // native code, so the worker thread keeps spinning and blocks
    // process exit. That is why this cannot live in the suite (it
    // would hang `dart test` at shutdown). See FfiJqRunner's doc.
  });
}
