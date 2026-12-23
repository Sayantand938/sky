import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

/// MistralSkyEngine — the pure engine behind the SkyEngine contract:
/// owns every store, persists settings/sessions, serves reports and
/// seeds memory, all without the frontend touching infrastructure.
void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sky_engine_test');
  });

  tearDown(() async => temp.delete(recursive: true));

  test('create loads default settings on a fresh dir; isLive', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    expect(engine.isLive, isTrue);
    expect(engine.settings, SkySettings.defaults);
  });

  test('create loads persisted settings', () async {
    final file = File('${temp.path}/sky_settings.json');
    await file.writeAsString(
      jsonEncode({'apiKey': 'saved-key', 'model': 'mistral-5-flash'}),
    );
    final engine = await MistralSkyEngine.create(dataDir: temp);
    expect(engine.settings.apiKey, 'saved-key');
    expect(engine.settings.model.id, 'mistral-5-flash');
  });

  test('saveSettings persists and reconfigures', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    final updated = engine.settings.copyWith(apiKey: 'new-key');
    await engine.saveSettings(updated);

    expect(engine.settings.apiKey, 'new-key');
    final reloaded = await MistralSkyEngine.create(dataDir: temp);
    expect(reloaded.settings.apiKey, 'new-key');
  });

  test('loadSession creates fresh when none; saveSession persists', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    final fresh = await engine.loadSession();
    expect(fresh.messages, isEmpty);

    final withMessages = fresh.copyWith(
      messages: [
        ChatMessage(
          id: 1,
          author: MessageAuthor.me,
          text: 'hi',
          sentAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
    await engine.saveSession(withMessages);

    final reloaded = await MistralSkyEngine.create(dataDir: temp);
    final latest = await reloaded.loadSession();
    expect(latest.id, fresh.id);
    expect(latest.messages, hasLength(1));
    expect(latest.messages.single.text, 'hi');
  });

  test('createSession persists a fresh session; old file kept', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    final first = await engine.loadSession();
    final second = await engine.createSession();

    expect(second.id, isNot(first.id));
    expect(second.messages, isEmpty);
    // Both files exist on disk.
    final files = Directory(
      '${temp.path}/sessions',
    ).listSync().whereType<File>().toList();
    expect(files, hasLength(2));
  });

  test('seedMemory writes agents.md once, never overwrites', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    await engine.seedMemory();
    final agents = File('${temp.path}/memory/agents.md');
    expect(await agents.exists(), isTrue);
    final first = await agents.readAsString();
    expect(first, contains('operating manual'));

    await agents.writeAsString('my edits');
    await engine.seedMemory();
    expect(await agents.readAsString(), 'my edits');
  });

  test('readReport returns html, null when missing, slugifies traversal', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    expect(await engine.readReport('nope.html'), isNull);

    final reports = Directory('${temp.path}/reports');
    await reports.create(recursive: true);
    await File('${reports.path}/daily.html').writeAsString('<html>hi</html>');
    expect(await engine.readReport('daily.html'), '<html>hi</html>');

    // Traversal is neutralized by slugification, not by escaping the
    // reports dir: '../secret.txt' resolves to 'secret.txt' → missing.
    expect(await engine.readReport('../secret.txt'), isNull);
    // Nothing usable remains → ArgumentError.
    await expectLater(engine.readReport('!!!'), throwsArgumentError);
  });

  test('replyTo delegates to the backend through the contract', () async {
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {'role': 'assistant', 'content': 'hey you'},
            },
          ],
        }),
        200,
      ),
    );
    final engine = await MistralSkyEngine.create(
      dataDir: temp,
      client: client,
    );
    await engine.saveSettings(engine.settings.copyWith(apiKey: 'k'));

    final reply = await engine.replyTo([
      ChatMessage(
        id: 1,
        author: MessageAuthor.me,
        text: 'hi',
        sentAt: DateTime.utc(2026, 1, 1),
      ),
    ]);
    expect(reply, 'hey you');
  });

  test('exportData archives memory only; importData restores it', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    await engine.seedMemory();
    await File('${temp.path}/memory/me.md').writeAsString('# Me');
    await File('${temp.path}/sky_settings.json').writeAsString('{"apiKey": "k"}');

    final archive = await engine.exportData();
    final decoded = jsonDecode(archive) as Map;
    final files = decoded['files'] as Map;
    expect(files.containsKey('memory/me.md'), isTrue);
    expect(files.keys.any((k) => k.contains('settings')), isFalse);

    // Wipe memory, then import — files come back.
    await Directory('${temp.path}/memory').delete(recursive: true);
    final written = await engine.importData(archive);
    expect(written, files.length);
    expect(
      await File('${temp.path}/memory/me.md').readAsString(),
      '# Me',
    );
  });

  test('importData rejects invalid archives without writing', () async {
    final engine = await MistralSkyEngine.create(dataDir: temp);
    await expectLater(
      engine.importData('{"app": "sky", "version": 1, "files": {"../x.md": "y"}}'),
      throwsArgumentError,
    );
    expect(await File('${temp.path}/x.md').exists(), isFalse);
  });
}
