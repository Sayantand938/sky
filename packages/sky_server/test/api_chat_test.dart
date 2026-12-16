import 'package:sky_core/sky_core.dart';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:test/test.dart';

class _FakeEngine implements ReplyEngine {
  String? lastKey;
  String? lastModel;

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    lastKey = apiKey;
    lastModel = model;
    return const ReplyResult('Sky reply');
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async => const ModelCatalog(
        defaultModel: ReplyEngine.defaultModel,
        models: [ModelInfo(id: 'deepseek-v4.1-flash', name: 'DeepSeek')],
      );
}

void main() {
  late AppDatabase db;
  late Handler handler;
  late _FakeEngine engine;

  setUp(() {
    db = AppDatabase.memory();
    engine = _FakeEngine();
    final chatRepo = DriftChatRepository(db);
    handler = createHandler(AppServices(
      backend: SkyBackend(
        chat: ChatService(
          chatRepo,
          engine: engine,
          actions: DriftPendingActionRepository(db),
        ),
        actions: ActionService(
          actions: DriftPendingActionRepository(db),
          messages: chatRepo,
          tools: const [],
        ),
        settings: SettingsService(DriftSettingsRepository(db)),
      ),
    ));
  });
  tearDown(() => db.close());

  Future<(int, Map<String, Object?>)> send(
    String method,
    String path, [
    Object? body,
    Map<String, String>? headers,
  ]) async {
    final response = await handler(Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        if (body != null) 'content-type': 'application/json',
        ...?headers,
      },
      body: body == null ? null : jsonEncode(body),
    ));
    final text = await response.readAsString();
    return (
      response.statusCode,
      text.isEmpty
          ? <String, Object?>{}
          : jsonDecode(text) as Map<String, Object?>,
    );
  }

  test('starts empty with a list envelope', () async {
    final (status, body) = await send('GET', '/api/messages');
    expect(status, 200);
    expect(body['messages'], isEmpty);
    expect(body['totalMessages'], 0);
  });

  test('a message stores the user message and AI reply', () async {
    final (status, body) = await send(
      'POST',
      '/api/messages',
      {'id': 'm1', 'text': 'hello'},
    );
    expect(status, 201);
    expect(body['totalMessages'], 2);
    expect(
      (body['replyMessage'] as Map<String, Object?>)['text'],
      'Sky reply',
    );

    final (_, list) = await send('GET', '/api/messages');
    expect(list['totalMessages'], 2);
    final messages = list['messages'] as List<Object?>;
    expect(messages, hasLength(2));
    expect((messages.first as Map<String, Object?>)['role'], 'user');
    expect((messages.last as Map<String, Object?>)['role'], 'bot');
  });

  test('DELETE clears the conversation', () async {
    await send('POST', '/api/messages', {'id': 'm1', 'text': 'hello'});

    final (status, body) = await send('DELETE', '/api/messages');
    expect(status, 200);
    expect(body['messages'], isEmpty);
    expect(body['totalMessages'], 0);
    expect((await send('GET', '/api/messages')).$2['totalMessages'], 0);
  });

  test('a repeated send id is idempotent', () async {
    final body = {'id': 'm1', 'text': 'hello'};
    expect((await send('POST', '/api/messages', body)).$1, 201);
    final (status, second) = await send('POST', '/api/messages', body);
    expect(status, 201);
    expect(second['totalMessages'], 2);
    expect((await send('GET', '/api/messages')).$2['totalMessages'], 2);
  });

  test('blank message is refused and names text', () async {
    final (status, body) =
        await send('POST', '/api/messages', {'id': 'm1', 'text': ' '});
    expect(status, 400);
    expect(body['field'], 'text');
  });

  test('non-string text names text', () async {
    final (status, body) =
        await send('POST', '/api/messages', {'id': 'm1', 'text': 7});
    expect(status, 400);
    expect(body['field'], 'text');
  });

  test('a non-object body is a shape error', () async {
    final (status, body) = await send('POST', '/api/messages', [1]);
    expect(status, 400);
    expect(body['field'], 'body');
  });

  test('malformed JSON is a shape error', () async {
    final response = await handler(Request(
      'POST',
      Uri.parse('http://localhost/api/messages'),
      headers: {'content-type': 'application/json'},
      body: '{not json',
    ));
    expect(response.statusCode, 400);
    expect((jsonDecode(await response.readAsString()) as Map)['field'], 'body');
  });

  test('writes require JSON content type', () async {
    final response = await handler(Request(
      'POST',
      Uri.parse('http://localhost/api/messages'),
      body: 'hello',
    ));
    expect(response.statusCode, 415);
  });

  test('non-local origins are refused unless portless localhost', () async {
    final remote = await handler(Request(
      'GET',
      Uri.parse('http://localhost/api/messages'),
      headers: {'origin': 'https://evil.example'},
    ));
    expect(remote.statusCode, 403);

    final local = await handler(Request(
      'GET',
      Uri.parse('http://localhost/api/messages'),
      headers: {'origin': 'https://sky.localhost'},
    ));
    expect(local.statusCode, 200);
  });

  test('contract exposes the message limits', () async {
    final (status, body) = await send('GET', '/api/contract');
    expect(status, 200);
    final chat = body['chat'] as Map<String, Object?>;
    expect(chat['textMaxLength'], 2000);
    expect(chat['idMaxLength'], 128);
    expect(chat['defaultModel'], ReplyEngine.defaultModel);
    expect(chat['defaultModelName'], ReplyEngine.defaultModelName);
  });

  test('models endpoint returns the catalog', () async {
    final (status, body) = await send('GET', '/api/models');
    expect(status, 200);
    expect(body['defaultModel'], 'deepseek-v4.1-flash');
    expect((body['models'] as List).first, containsPair('id', 'deepseek-v4.1-flash'));
  });

  test('forwards api key and keeps the default model fixed', () async {
    final (status, _) = await send(
      'POST',
      '/api/messages',
      {'id': 'm1', 'text': 'hello', 'apiKey': 'k1', 'model': 'grok-4.7'},
    );
    expect(status, 201);
    expect(engine.lastKey, 'k1');
    expect(engine.lastModel, isNull);
  });

  test('contract exposes settings limits too', () async {
    final (status, body) = await send('GET', '/api/contract');
    expect(status, 200);
    final settings = body['settings'] as Map<String, Object?>;
    expect(settings['themeDefault'], AppSettings.defaultTheme.name);
    expect(settings['themeValues'], SettingsLimits.themeValues);
  });

  test('settings default to system and PATCH keeps partial semantics', () async {
    final (status, body) = await send('GET', '/api/settings');
    expect(status, 200);
    expect(body['theme'], 'system');

    final (patchedStatus, patched) = await send(
      'PATCH',
      '/api/settings',
      {'theme': 'dark'},
    );
    expect(patchedStatus, 200);
    expect(patched['theme'], 'dark');

    final (keepStatus, kept) = await send('PATCH', '/api/settings', {});
    expect(keepStatus, 200);
    expect(kept['theme'], 'dark');

    final (_, loaded) = await send('GET', '/api/settings');
    expect(loaded['theme'], 'dark');
  });

  test('invalid theme is refused and names theme', () async {
    final (status, body) = await send(
      'PATCH',
      '/api/settings',
      {'theme': 'neon'},
    );
    expect(status, 400);
    expect(body['field'], 'theme');
  });

  test('unknown route is 404', () async {
    expect((await send('GET', '/api/nope')).$1, 404);
  });
}
