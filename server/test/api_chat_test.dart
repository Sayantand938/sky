import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late Handler handler;

  setUp(() {
    db = AppDatabase.memory();
    handler = createHandler(AppServices(
      chat: ChatService(DriftChatRepository(db)),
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

  test('ping stores the message and pong reply', () async {
    final (status, body) = await send(
      'POST',
      '/api/messages',
      {'id': 'm1', 'text': 'ping'},
    );
    expect(status, 201);
    expect(body['totalMessages'], 2);
    expect(
      (body['replyMessage'] as Map<String, Object?>)['text'],
      'pong',
    );

    final (_, list) = await send('GET', '/api/messages');
    expect(list['totalMessages'], 2);
    final messages = list['messages'] as List<Object?>;
    expect(messages, hasLength(2));
    expect((messages.first as Map<String, Object?>)['role'], 'user');
    expect((messages.last as Map<String, Object?>)['role'], 'bot');
  });

  test('DELETE clears the conversation', () async {
    await send('POST', '/api/messages', {'id': 'm1', 'text': 'ping'});

    final (status, body) = await send('DELETE', '/api/messages');
    expect(status, 200);
    expect(body['messages'], isEmpty);
    expect(body['totalMessages'], 0);
    expect((await send('GET', '/api/messages')).$2['totalMessages'], 0);
  });

  test('a repeated send id is idempotent', () async {
    final body = {'id': 'm1', 'text': 'ping'};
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
  });

  test('unknown route is 404', () async {
    expect((await send('GET', '/api/nope')).$1, 404);
  });
}
