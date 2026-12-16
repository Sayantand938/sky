import 'dart:io';

import 'package:sky_server/src/config.dart';
import 'package:test/test.dart';

void main() {
  test('ServerConfig parses SKY_RUN_LOG with a data/runs.log default', () {
    final defaults = ServerConfig.fromEnvironment(const {});
    expect(defaults.runLog, ServerDefaults.defaultRunLog);
    expect(defaults.runLog, 'data/runs.log');

    final configured = ServerConfig.fromEnvironment(const {
      EnvKeys.runLog: ' /tmp/custom-runs.log ',
    });
    expect(configured.runLog, '/tmp/custom-runs.log');
  });

  test('RunLogWriter appends timestamped UTC lines and creates directories',
      () {
    final temp = Directory.systemTemp.createTempSync('sky-run-log-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final path = '${temp.path}/nested/runs.log';
    final writer = RunLogWriter(
      path,
      now: () => DateTime.utc(2026, 12, 15, 10, 5, 6),
    );

    writer.append('run stats 1');
    writer.append('run stats 2');

    final lines = File(path).readAsLinesSync();
    expect(lines, [
      '2026-12-15T10:05:06.000Z run stats 1',
      '2026-12-15T10:05:06.000Z run stats 2',
    ]);
  });

  test('RunLogWriter ignores write failures', () {
    final temp = Directory.systemTemp.createTempSync('sky-run-log-fail-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final blocker = File('${temp.path}/blocker')..writeAsStringSync('x');
    final writer = RunLogWriter('${blocker.path}/runs.log');

    expect(() => writer.append('line'), returnsNormally);
  });
}
