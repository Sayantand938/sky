part of 'session_query_analysis_test.dart';

void _registerMalformedTest() {
  test('malformed model tool calls return error JSON and the loop recovers',
      () async {
    final dir = await Directory.systemTemp.createTemp('sky_session_bad_tools_');
    final dbFile = File('${dir.path}/sky.sqlite');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    AppDatabase? db;
    try {
      db = AppDatabase.file(dbFile);
      final repo = DriftSessionRepository(db);
      final fixedNow = DateTime.utc(2026, 3, 3, 8);
      final tools = [
        ...SessionTools(repo, now: () => fixedNow).tools,
        ...DatabaseQueryTools(path: dbFile.path).tools,
      ];
      final requests = <Map<String, Object?>>[];
      final errors = <Object?>[];
      var round = 0;
      server.listen((request) async {
        try {
          final body = await utf8.decoder.bind(request).join();
          final decoded = jsonDecode(body) as Map<String, Object?>;
          requests.add(decoded);
          final currentRound = round++;
          Map<String, Object?> assistant;
          if (currentRound == 0) {
            assistant = _toolCallMessage(
              'Trying malformed calls.',
              [
                _toolCall('call_bad_json', 'timer', '{not-json'),
                _toolCall('call_unknown', 'nonexistent_tool', '{}'),
                _toolCall(
                  'call_bad_tags',
                  'timer',
                  jsonEncode({'op': 'start', 'tags': 'not-a-list'}),
                ),
                _toolCall(
                  'call_bad_time',
                  'timer',
                  jsonEncode({'op': 'start', 'startedAt': 'not-a-date'}),
                ),
                _toolCall('call_non_object', 'timer', '[]'),
              ],
            );
          } else if (currentRound == 1) {
            assistant = _toolCallMessage(
              'Recovering with a valid call.',
              [
                _toolCall(
                  'call_good',
                  'timer',
                  jsonEncode({
                    'op': 'start',
                    'description': ' recovered ',
                    'category': 'work',
                    'tags': ['a', 'a'],
                  }),
                ),
                _toolCall('call_list', 'timer', jsonEncode({'op': 'list'})),
              ],
            );
          } else {
            assistant = {
              'role': 'assistant',
              'content': 'Recovered successfully.',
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
            text: 'Start a work session.',
            createdAt: fixedNow,
          ),
        ],
        apiKey: 'test-key',
      );
      expect(errors, isEmpty);
      expect(reply.text, 'Recovered successfully.');
      expect(requests, hasLength(3));
      final finalMessages = _messagesOf(requests.last);
      final toolMessages = finalMessages
          .where((message) => message['role'] == 'tool')
          .toList();
      expect(toolMessages, hasLength(7));
      final resultsById = <String, Map<String, Object?>>{
        for (final message in toolMessages)
          message['tool_call_id'] as String:
              _decodeMap(message['content'] as String),
      };
      expect(
        resultsById['call_bad_json']!['error'],
        'Tool arguments were not valid JSON.',
      );
      expect(
        resultsById['call_unknown']!['error'],
        'Unknown tool: nonexistent_tool',
      );
      expect(resultsById['call_bad_tags']!['error'], 'tags must be a list');
      expect(resultsById['call_bad_time']!['error'], contains('startedAt'));
      expect(
        resultsById['call_non_object']!['error'],
        'Tool arguments must be a JSON object.',
      );
      final good = resultsById['call_good']!;
      expect(good['error'], isNull);
      final started = (good['session'] as Map).cast<String, Object?>();
      expect(started['description'], 'recovered');
      expect(started['category'], 'work');
      expect(started['tags'], ['a']);
      final storedSessions = await stored(repo);
      expect(storedSessions, hasLength(1));
      expect(storedSessions.single.id, started['id']);
    } finally {
      await server.close(force: true);
      await db?.close();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    }
  });
}
