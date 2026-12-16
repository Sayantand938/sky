import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// One way into the core. Every method returns wire JSON and throws
/// [ApiFailure] on a refusal, so the same scenarios prove that the facade
/// (what Flutter calls) and HTTP (what the web calls) behave the same.
abstract interface class SkyDriver {
  Future<Map<String, Object?>> listChat();
  Future<Map<String, Object?>> send({required String id, required String text});
  Future<Map<String, Object?>> clearChat();
  Future<Map<String, Object?>> loadSettings();
  Future<Map<String, Object?>> patchSettings({String? theme});
  int get replyCalls;
  Future<void> close();
}

Matcher refused(int status, [String? field]) => throwsA(
      isA<ApiFailure>()
          .having((f) => f.statusCode, 'statusCode', status)
          .having((f) => f.field, 'field', field),
    );

class ScenarioEngine implements ReplyEngine {
  int calls = 0;

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    calls++;
    return const ReplyResult('Scenario reply');
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async => const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [ModelInfo(id: 'deepseek-v4.1-flash', name: 'DeepSeek')],
      );
}

/// The facade driver: what the Flutter app calls.
class ScenarioFacadeDriver implements SkyDriver {
  ScenarioFacadeDriver(this.db, this.backend, this.engine);

  final AppDatabase db;
  final SkyBackend backend;
  final ScenarioEngine engine;

  @override
  int get replyCalls => engine.calls;

  @override
  Future<Map<String, Object?>> listChat() async =>
      (await backend.loadChat()).toJson();

  @override
  Future<Map<String, Object?>> send({
    required String id,
    required String text,
  }) async =>
      (await backend.sendOnce(id: id, text: text)).toJson();

  @override
  Future<Map<String, Object?>> clearChat() async =>
      (await backend.clearConversation()).toJson();

  @override
  Future<Map<String, Object?>> loadSettings() async =>
      (await backend.loadSettings()).toJson();

  @override
  Future<Map<String, Object?>> patchSettings({String? theme}) async =>
      (await backend.patchSettings(theme: theme)).toJson();

  @override
  Future<void> close() => backend.close();
}

Future<ScenarioFacadeDriver> openScenarioFacade() async {
  final db = AppDatabase.memory();
  final engine = ScenarioEngine();
  final now = DateTime.utc(2026, 12, 15, 10);
  final chatRepo = DriftChatRepository(db);
  final actions = DriftPendingActionRepository(db);
  final backend = SkyBackend(
    chat: ChatService(
      chatRepo,
      engine: engine,
      actions: actions,
      now: () => now,
    ),
    actions: ActionService(
      actions: actions,
      messages: chatRepo,
      tools: const [],
      now: () => now,
    ),
    settings: SettingsService(DriftSettingsRepository(db)),
    onClose: db.close,
  );
  return ScenarioFacadeDriver(db, backend, engine);
}

void skyScenarios(Future<SkyDriver> Function() open) {
  late SkyDriver d;
  setUp(() async => d = await open());
  tearDown(() => d.close());

  test('a chat list is an envelope with totalMessages', () async {
    final page = await d.listChat();
    expect(page['messages'], isEmpty);
    expect(page['totalMessages'], 0);
  });

  test('sending stores the user message and reply and counts both', () async {
    final sent = await d.send(id: 'm1', text: 'hello');
    expect(sent['totalMessages'], 2);
    expect((sent['userMessage'] as Map)['role'], 'user');
    expect((sent['replyMessage'] as Map)['text'], 'Scenario reply');

    final page = await d.listChat();
    expect(page['totalMessages'], 2);
    expect(
      [for (final m in page['messages'] as List) (m as Map)['role']],
      ['user', 'bot'],
    );
  });

  test('a repeated send id returns the saved exchange without a new model call',
      () async {
    await d.send(id: 'm1', text: 'hello');
    final replay = await d.send(id: 'm1', text: 'different');
    expect(replay['totalMessages'], 2);
    expect((replay['userMessage'] as Map)['text'], 'hello');
    expect(d.replyCalls, 1);
    expect((await d.listChat())['totalMessages'], 2);
  });

  test('blank text is refused and names text', () async {
    await expectLater(
      d.send(id: 'm1', text: '   '),
      refused(400, 'text'),
    );
  });

  test('an empty or overlong id is refused and names id', () async {
    await expectLater(d.send(id: '', text: 'hi'), refused(400, 'id'));
    await expectLater(
      d.send(id: 'x' * (MessageLimits.idMaxLength + 1), text: 'hi'),
      refused(400, 'id'),
    );
  });

  test('text over the limit is refused and names text', () async {
    await expectLater(
      d.send(id: 'm1', text: 'x' * (MessageLimits.textMaxLength + 1)),
      refused(400, 'text'),
    );
  });

  test('new chat clears messages and totalMessages', () async {
    await d.send(id: 'm1', text: 'hello');
    final cleared = await d.clearChat();
    expect(cleared['messages'], isEmpty);
    expect(cleared['totalMessages'], 0);
    expect((await d.listChat())['totalMessages'], 0);
  });

  test('settings default to the core default theme', () async {
    final settings = await d.loadSettings();
    expect(settings['theme'], AppSettings.defaultTheme.name);
  });

  test('PATCH settings keeps absent theme and persists a valid theme', () async {
    final kept = await d.patchSettings();
    expect(kept['theme'], AppSettings.defaultTheme.name);

    final saved = await d.patchSettings(theme: 'dark');
    expect(saved['theme'], 'dark');
    expect((await d.loadSettings())['theme'], 'dark');
  });

  test('an unknown theme is refused and names theme', () async {
    await expectLater(
      d.patchSettings(theme: 'neon'),
      refused(400, 'theme'),
    );
  });
}
