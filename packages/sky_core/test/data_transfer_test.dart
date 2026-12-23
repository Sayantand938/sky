import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

/// exportSkyData / importSkyData — the versioned, validated memory
/// archive format. Round-trip, validation, replace semantics.
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sky_data_transfer_test');
  });

  tearDown(() async => temp.delete(recursive: true));

  Future<void> seedMemory() async {
    await Directory('${temp.path}/memory/journal').create(recursive: true);
    await File('${temp.path}/memory/agents.md').writeAsString('# Sky');
    await File('${temp.path}/memory/me.md').writeAsString('# Me');
    await File(
      '${temp.path}/memory/time_entries.json',
    ).writeAsString('{"entries": []}');
    await File(
      '${temp.path}/memory/journal/entries.json',
    ).writeAsString('{"days": {}}');
    // Non-memory files that must never be archived.
    await File('${temp.path}/sky_settings.json').writeAsString('{"apiKey": "x"}');
    await Directory('${temp.path}/sessions').create();
    await File('${temp.path}/sessions/s.json').writeAsString('{}');
  }

  test('export includes memory .md/.json recursively, nothing else', () async {
    await seedMemory();
    final archive = jsonDecode(await exportSkyData(temp)) as Map;
    expect(archive['app'], 'sky');
    expect(archive['version'], 1);
    final files = archive['files'] as Map;
    expect(files.keys.toSet(), {
      'memory/agents.md',
      'memory/me.md',
      'memory/time_entries.json',
      'memory/journal/entries.json',
    });
    expect(files['memory/agents.md'], '# Sky');
    // Settings and sessions are excluded.
    expect(files.keys.any((k) => k.contains('settings')), isFalse);
    expect(files.keys.any((k) => k.contains('sessions')), isFalse);
  });

  test('export of an empty data dir yields an empty files map', () async {
    final archive = jsonDecode(await exportSkyData(temp)) as Map;
    expect((archive['files'] as Map), isEmpty);
  });

  test('round-trip: import into a fresh dir restores every file', () async {
    await seedMemory();
    final archive = await exportSkyData(temp);

    final target = await Directory.systemTemp.createTemp('sky_import_target');
    addTearDown(() => target.delete(recursive: true));
    final written = await importSkyData(target, archive);
    expect(written, 4);
    expect(
      await File('${target.path}/memory/agents.md').readAsString(),
      '# Sky',
    );
    expect(
      await File('${target.path}/memory/journal/entries.json').readAsString(),
      '{"days": {}}',
    );
  });

  test('import replaces contained files, leaves others untouched', () async {
    await seedMemory();
    final archive = await exportSkyData(temp);

    // Mutate one archived file and add an extra file after export.
    await File('${temp.path}/memory/agents.md').writeAsString('# Changed');
    await File('${temp.path}/memory/extra.md').writeAsString('# Extra');

    final written = await importSkyData(temp, archive);
    expect(written, 4);
    expect(
      await File('${temp.path}/memory/agents.md').readAsString(),
      '# Sky',
    );
    expect(
      await File('${temp.path}/memory/extra.md').readAsString(),
      '# Extra',
    );
  });

  test('import rejects a non-Sky archive', () async {
    await expectLater(
      importSkyData(temp, jsonEncode({'app': 'other', 'version': 1, 'files': {}})),
      throwsFormatException,
    );
  });

  test('import rejects an unsupported version', () async {
    await expectLater(
      importSkyData(temp, jsonEncode({'app': 'sky', 'version': 99, 'files': {}})),
      throwsFormatException,
    );
  });

  test('import rejects malformed JSON', () async {
    await expectLater(
      importSkyData(temp, 'not json{'),
      throwsFormatException,
    );
  });

  test('import rejects paths outside memory/', () async {
    final archive = jsonEncode({
      'app': 'sky',
      'version': 1,
      'files': {'sky_settings.json': '{"apiKey": "evil"}'},
    });
    await expectLater(importSkyData(temp, archive), throwsArgumentError);
    expect(await File('${temp.path}/sky_settings.json').exists(), isFalse);
  });

  test('import rejects traversal paths and writes nothing', () async {
    final archive = jsonEncode({
      'app': 'sky',
      'version': 1,
      'files': {
        'memory/ok.md': 'fine',
        'memory/../../evil.md': 'evil',
      },
    });
    await expectLater(importSkyData(temp, archive), throwsArgumentError);
    expect(await File('${temp.path}/memory/ok.md').exists(), isFalse);
    expect(await File('${temp.path}/evil.md').exists(), isFalse);
  });

  test('import rejects absolute paths', () async {
    final archive = jsonEncode({
      'app': 'sky',
      'version': 1,
      'files': {'/etc/passwd': 'evil'},
    });
    await expectLater(importSkyData(temp, archive), throwsArgumentError);
  });

  test('import rejects non-md/json extensions', () async {
    final archive = jsonEncode({
      'app': 'sky',
      'version': 1,
      'files': {'memory/secret.exe': 'evil'},
    });
    await expectLater(importSkyData(temp, archive), throwsArgumentError);
  });
}
