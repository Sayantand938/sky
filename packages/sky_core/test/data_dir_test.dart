import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

/// resolveSkyDataDirCore — the pure-Dart data-dir resolution shared
/// by every frontend. Portable mode wins; then platform defaults.
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sky_data_dir_test');
  });

  tearDown(() async => temp.delete(recursive: true));

  test('portable mode: cwd holding sky_settings.json wins', () async {
    await File('${temp.path}/sky_settings.json').writeAsString('{}');
    final dir = await resolveSkyDataDirCore(
      cwd: temp,
      environment: {'HOME': '/nonexistent'},
      isAndroid: false,
      isLinux: true,
    );
    expect(dir.path, temp.path);
  });

  test('portable mode: cwd holding memory/ wins', () async {
    await Directory('${temp.path}/memory').create();
    final dir = await resolveSkyDataDirCore(
      cwd: temp,
      environment: {'HOME': '/nonexistent'},
      isAndroid: false,
      isLinux: true,
    );
    expect(dir.path, temp.path);
  });

  test('portable mode: cwd holding sessions/ wins', () async {
    await Directory('${temp.path}/sessions').create();
    final dir = await resolveSkyDataDirCore(
      cwd: temp,
      environment: {'HOME': '/nonexistent'},
      isAndroid: false,
      isLinux: true,
    );
    expect(dir.path, temp.path);
  });

  test('linux: XDG_DATA_HOME is used when cwd holds no sky data', () async {
    final cwd = Directory('${temp.path}/cwd')..createSync();
    final dir = await resolveSkyDataDirCore(
      cwd: cwd,
      environment: {'HOME': '/home/x', 'XDG_DATA_HOME': '${temp.path}/xdg'},
      isAndroid: false,
      isLinux: true,
    );
    expect(dir.path, '${temp.path}/xdg/sky');
    expect(dir.existsSync(), isTrue);
  });

  test('linux: defaults to ~/.local/share/sky without XDG_DATA_HOME', () async {
    final cwd = Directory('${temp.path}/cwd')..createSync();
    final dir = await resolveSkyDataDirCore(
      cwd: cwd,
      environment: {'HOME': temp.path},
      isAndroid: false,
      isLinux: true,
    );
    expect(dir.path, '${temp.path}/.local/share/sky');
  });

  test('android: uses the provided documents directory', () async {
    final cwd = Directory('${temp.path}/cwd')..createSync();
    final dir = await resolveSkyDataDirCore(
      cwd: cwd,
      environment: {},
      isAndroid: true,
      isLinux: false,
      androidDocumentsDir: () async => Directory('${temp.path}/docs'),
    );
    expect(dir.path, '${temp.path}/docs/sky');
  });

  test('android without provider (pure-Dart CLI): falls back to cwd', () async {
    final cwd = Directory('${temp.path}/cwd')..createSync();
    final dir = await resolveSkyDataDirCore(
      cwd: cwd,
      environment: {},
      isAndroid: true,
      isLinux: false,
    );
    expect(dir.path, cwd.path);
  });

  test('other platforms: falls back to cwd', () async {
    final cwd = Directory('${temp.path}/cwd')..createSync();
    final dir = await resolveSkyDataDirCore(
      cwd: cwd,
      environment: {},
      isAndroid: false,
      isLinux: false,
    );
    expect(dir.path, cwd.path);
  });
}
