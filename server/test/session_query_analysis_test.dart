import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:test/test.dart';

part 'session_query_malformed_part.dart';

List<Map<String, Object?>> _messagesOf(Map<String, Object?> request) =>
    (request['messages'] as List).cast<Map<String, Object?>>();

Map<String, Object?> _decodeMap(String raw) =>
    jsonDecode(raw) as Map<String, Object?>;

Map<String, Object?> _toolCallMessage(
  String content,
  List<Map<String, Object?>> toolCalls,
) =>
    {
      'role': 'assistant',
      'content': content,
      'tool_calls': toolCalls,
    };

Map<String, Object?> _toolCall(
  String id,
  String name,
  String arguments,
) =>
    {
      'id': id,
      'type': 'function',
      'function': {'name': name, 'arguments': arguments},
    };

void main() {
  test('engine runs consolidated timer, query and document tools end to end',
      () async {
    final dir = await Directory.systemTemp.createTemp('sky_session_e2e_');
    final docsDir = Directory('${dir.path}/docs')..createSync();
    File('${docsDir.path}/notes.md').writeAsStringSync('# Notes\n');
    final dbFile = File('${dir.path}/sky.sqlite');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AppDatabase? db;
    try {
      db = AppDatabase.file(dbFile);
      final repo = DriftSessionRepository(db);
      final fixedNow = DateTime.utc(2026, 3, 2, 10, 30);
      final tools = [
        ...SessionTools(repo, now: () => fixedNow).tools,
        ...DatabaseQueryTools(path: dbFile.path).tools,
        ...DocumentTools(root: docsDir.path).tools,
      ];
      const sql = '''
SELECT category,
  CAST(ROUND(SUM(
    COALESCE(julianday(stopped_at), julianday('2026-03-02T10:30:00.000Z'))
    - julianday(started_at)) * 86400) AS INTEGER) AS total_seconds,
  COUNT(*) AS session_count
FROM sessions
WHERE started_at >= '2026-03-02T00:00:00.000Z'
  AND started_at < '2026-03-09T00:00:00.000Z'
GROUP BY category
ORDER BY category
''';
      final requests = <Map<String, Object?>>[];
      final errors = <Object?>[];
      final toolPayloads = <String, Map<String, Object?>>{};
      var round = 0;
      server.listen((request) async {
        try {
          final body = await utf8.decoder.bind(request).join();
          final decoded = jsonDecode(body) as Map<String, Object?>;
          requests.add(decoded);
          final currentRound = round++;
          final messages = _messagesOf(decoded);
          Map<String, Object?> assistant;
          if (currentRound == 0) {
            assistant = _toolCallMessage(
              'Starting the study session.',
              [
                _toolCall(
                  'call_start',
                  'timer',
                  jsonEncode({
                    'op': 'start',
                    'description': 'Deep work',
                    'category': 'study',
                    'tags': ['focus'],
                    'startedAt': '2026-03-02T09:00:00Z',
                  }),
                ),
                _toolCall(
                  'call_docs',
                  'documents',
                  jsonEncode({'op': 'list'}),
                ),
              ],
            );
          } else if (currentRound == 1) {
            final toolMessages = messages
                .where((message) => message['role'] == 'tool')
                .toList();
            final startResult = _decodeMap(
              toolMessages.firstWhere(
                (message) => message['tool_call_id'] == 'call_start',
              )['content'] as String,
            );
            toolPayloads['start'] = startResult;
            final session =
                (startResult['session'] as Map).cast<String, Object?>();
            assistant = _toolCallMessage(
              'Stopping the session and querying.',
              [
                _toolCall(
                  'call_stop',
                  'timer',
                  jsonEncode({'op': 'stop', 'id': session['id']}),
                ),
                _toolCall(
                  'call_query',
                  'query_data',
                  jsonEncode({'sql': sql}),
                ),
              ],
            );
          } else {
            final toolMessages = messages
                .where((message) => message['role'] == 'tool')
                .toList();
            final stopResult = _decodeMap(
              toolMessages.lastWhere(
                (message) => message['tool_call_id'] == 'call_stop',
              )['content'] as String,
            );
            final queryResult = _decodeMap(
              toolMessages.lastWhere(
                (message) => message['tool_call_id'] == 'call_query',
              )['content'] as String,
            );
            toolPayloads['stop'] = stopResult;
            toolPayloads['query'] = queryResult;
            assistant = {
              'role': 'assistant',
              'content': 'You studied 90 minutes this week.',
            };
          }
          request.response.headers.contentType = ContentType.json;
          request.response.write(jsonEncode({
            'choices': [
              {'message': assistant},
            ],
          }));
          await request.response.close();
        } catch (error, stack) {
          errors.add('$error\n$stack');
          try {
            request.response.statusCode = 500;
            request.response.write(jsonEncode({'error': '$error'}));
            await request.response.close();
          } catch (_) {
            // The client already closed the connection.
          }
        }
      });

      final engine = OpenCodeGoReplyEngine(
        baseUrl: 'http://${server.address.host}:${server.port}',
        now: () => fixedNow,
        tools: tools,
      );
      final reply = await engine.replyTo(
        [
          ChatMessage(
            id: 'u1',
            role: MessageRole.user,
            text: 'Log my study session and summarise this week.',
            createdAt: fixedNow,
          ),
        ],
        apiKey: 'test-key',
      );

      expect(errors, isEmpty);
      expect(reply.text, 'You studied 90 minutes this week.');
      expect(requests, hasLength(3));
      final firstRequest = requests.first;
      expect(firstRequest['model'], ReplyEngine.defaultModel);
      expect(firstRequest['stream'], false);
      expect(firstRequest['tool_choice'], 'auto');
      expect(requests.last['tool_choice'], 'auto');
      final toolSchemas = (firstRequest['tools'] as List).cast<Map>();
      final toolNames = toolSchemas
          .map((tool) => ((tool['function'] as Map)['name']) as String)
          .toList();
      expect(
        toolNames,
        ['timer', 'query_data', 'describe_schema', 'documents'],
      );
      final firstMessages = _messagesOf(firstRequest);
      final staticPrompt = firstMessages.first['content'] as String;
      expect(staticPrompt, isNot(contains('Current local time')));
      expect(staticPrompt, contains('timer'));
      expect(staticPrompt, contains('documents'));
      expect(staticPrompt, contains('You have server-side tools: '));
      final trailing = firstMessages.lastWhere(
        (message) => message['role'] == 'system',
      )['content'] as String;
      expect(trailing, contains('Current local time: '));
      expect(trailing, contains('UTC: 2026-03-02 10:30Z'));

      final started = (toolPayloads['start']!['session'] as Map)
          .cast<String, Object?>();
      final sessionId = started['id'] as String;
      expect(started['description'], 'Deep work');
      expect(started['category'], 'study');
      expect(started['tags'], ['focus']);
      expect(started['startedAt'], '2026-03-02T09:00:00.000Z');
      expect(started['active'], true);

      final stopped =
          (toolPayloads['stop']!['session'] as Map).cast<String, Object?>();
      expect(stopped['id'], sessionId);
      expect(stopped['stoppedAt'], '2026-03-02T10:30:00.000Z');
      expect(stopped['durationSeconds'], 5400);
      expect(stopped['active'], false);

      final queryResult = toolPayloads['query']!;
      expect(queryResult['error'], isNull);
      expect(
        queryResult['columns'],
        ['category', 'total_seconds', 'session_count'],
      );
      expect(queryResult['rows'], [
        ['study', 5400, 1],
      ]);

      final stored = await repo.list(const SessionQuery());
      expect(stored, hasLength(1));
      expect(stored.single.id, sessionId);
      expect(stored.single.description, 'Deep work');
      expect(stored.single.stoppedAt, fixedNow);
      expect(await repo.findActive(), isNull);
    } finally {
      await server.close(force: true);
      await db?.close();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    }
  });
  _registerMalformedTest();
}
Future<List<Session>> stored(DriftSessionRepository repo) =>
    repo.list(const SessionQuery());
