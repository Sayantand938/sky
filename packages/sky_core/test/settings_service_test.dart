import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

class _MemorySettingsRepository implements SettingsRepository {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

void main() {
  late _MemorySettingsRepository repository;
  late SettingsService service;

  setUp(() {
    repository = _MemorySettingsRepository();
    service = SettingsService(repository);
  });

  test('defaults to system theme and the DeepSeek model', () async {
    final settings = await service.load();
    expect(settings.theme, ThemePreference.system);
    expect(settings.model, ChatModel.deepseekFlash);
    expect(settings.model.id, 'deepseek-v4.1-flash');
    expect(settings.model.effort, 'high');
    expect(AppSettings.defaults.model, ChatModel.deepseekFlash);
  });

  test('patch model persists and loads back', () async {
    await service.patch(model: 'museEmber');
    expect(repository.values['model'], 'museEmber');
    final settings = await service.load();
    expect(settings.model, ChatModel.museEmber);
    expect(settings.model.id, 'muse-ember-1.1');
    expect(settings.model.effort, 'xhigh');
  });

  test('setModel writes the model key', () async {
    await service.setModel(ChatModel.museEmber);
    expect(repository.values['model'], 'museEmber');
    expect((await service.load()).model, ChatModel.museEmber);
  });

  test('patch theme leaves the stored model untouched', () async {
    await service.patch(model: 'museEmber');
    await service.patch(theme: 'dark');
    final settings = await service.load();
    expect(settings.theme, ThemePreference.dark);
    expect(settings.model, ChatModel.museEmber);
  });

  test('unknown model is a field error and stores nothing', () async {
    await expectLater(
      service.patch(model: 'nope'),
      throwsA(
        isA<ApiFailure>().having((e) => e.field, 'field', 'model'),
      ),
    );
    expect(repository.values, isNot(contains('model')));
  });

  test('unknown stored model falls back to the default', () async {
    repository.values['model'] = 'retired-model';
    expect((await service.load()).model, ChatModel.deepseekFlash);
  });
}
