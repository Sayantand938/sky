import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky/storage_paths.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sky_paths_test');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('portable mode: cwd holding memory/ wins', () async {
    final cwd = Directory('${temp.path}/portable')..createSync();
    Directory('${cwd.path}/memory').createSync();
    final resolved = await resolveSkyDataDir(cwd: cwd);
    expect(resolved.path, cwd.path);
  });

  test('portable mode: cwd holding sky_settings.json wins', () async {
    final cwd = Directory('${temp.path}/portable2')..createSync();
    File('${cwd.path}/sky_settings.json').createSync();
    final resolved = await resolveSkyDataDir(cwd: cwd);
    expect(resolved.path, cwd.path);
  });

  test('portable mode: cwd holding sessions/ wins', () async {
    final cwd = Directory('${temp.path}/portable3')..createSync();
    Directory('${cwd.path}/sessions').createSync();
    final resolved = await resolveSkyDataDir(cwd: cwd);
    expect(resolved.path, cwd.path);
  });

  test('Linux default: XDG_DATA_HOME/sky, created if missing', () async {
    final cwd = Directory('${temp.path}/bare')..createSync();
    final xdg = Directory('${temp.path}/xdg');
    final resolved = await resolveSkyDataDir(
      cwd: cwd,
      environment: {'XDG_DATA_HOME': xdg.path, 'HOME': temp.path},
      isAndroid: false,
      isLinux: true,
    );
    expect(resolved.path, '${xdg.path}/sky');
    expect(await resolved.exists(), isTrue);
  });

  test('Linux default: falls back to HOME/.local/share/sky', () async {
    final cwd = Directory('${temp.path}/bare2')..createSync();
    final resolved = await resolveSkyDataDir(
      cwd: cwd,
      environment: {'HOME': temp.path},
      isAndroid: false,
      isLinux: true,
    );
    expect(resolved.path, '${temp.path}/.local/share/sky');
  });

  test('Android default: documents dir + /sky', () async {
    final cwd = Directory('${temp.path}/bare3')..createSync();
    final docs = Directory('${temp.path}/docs')..createSync();
    final resolved = await resolveSkyDataDir(
      cwd: cwd,
      isAndroid: true,
      isLinux: false,
      androidDocumentsDir: () async => docs,
    );
    expect(resolved.path, '${docs.path}/sky');
    expect(await resolved.exists(), isTrue);
  });

  test('other platforms: cwd fallback', () async {
    final cwd = Directory('${temp.path}/bare4')..createSync();
    final resolved = await resolveSkyDataDir(
      cwd: cwd,
      isAndroid: false,
      isLinux: false,
    );
    expect(resolved.path, cwd.path);
  });
}
