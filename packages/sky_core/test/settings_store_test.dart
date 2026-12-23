import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory dir;
  late SettingsStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sky_settings_test');
    store = SettingsStore(File('${dir.path}/sky_settings.json'));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('missing file yields the fallback', () async {
    const fallback = SkySettings(apiKey: 'seed-key');
    final loaded = await store.load(fallback: fallback);
    expect(loaded.apiKey, 'seed-key');
    expect(loaded.model, SkyModel.nano5);
  });

  test('save then load round-trips every field', () async {
    const saved = SkySettings(
      apiKey: 'secret',
      model: SkyModel.flash5,
    );
    await store.save(saved);
    final loaded = await store.load();
    expect(loaded.apiKey, 'secret');
    expect(loaded.model, SkyModel.flash5);
  });

  test('corrupt JSON yields the fallback', () async {
    await store.file.writeAsString('{not json');
    final loaded = await store.load();
    expect(loaded.apiKey, '');
    expect(loaded.model, SkyModel.nano5);
  });

  test('unrecognizable shape yields the fallback', () async {
    await store.file.writeAsString('{"model": 42}');
    final loaded = await store.load(
      fallback: const SkySettings(apiKey: 'fb'),
    );
    expect(loaded.apiKey, 'fb');
  });

  test('missing model falls back to Nano 5', () async {
    await store.file.writeAsString('{"apiKey": "k"}');
    final loaded = await store.load();
    expect(loaded.apiKey, 'k');
    expect(loaded.model, SkyModel.nano5);
  });

  test('unknown model id falls back to Nano 5', () async {
    await store.file.writeAsString('{"apiKey": "k", "model": "gpt-4"}');
    final loaded = await store.load();
    expect(loaded.model, SkyModel.nano5);
  });

  test('legacy provider files load — extra keys ignored', () async {
    // Pre-restriction format: provider/customEndpoint are gone, the
    // endpoint is fixed to Mistral, and the model id still parses.
    await store.file.writeAsString(
      '{"apiKey": "k", "provider": "custom", '
      '"model": "mistral-5-flash", '
      '"customEndpoint": "https://example.com/v1/chat/completions"}',
    );
    final loaded = await store.load();
    expect(loaded.apiKey, 'k');
    expect(loaded.model, SkyModel.flash5);
  });
}
