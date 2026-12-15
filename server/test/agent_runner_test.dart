import 'dart:async';
import 'dart:convert';

import 'package:sky_server/src/application/agent_runner.dart';
import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:test/test.dart';

class _FakeTool implements AssistantTool {
  _FakeTool(this.name, this.handler);

  @override
  final String name;
  final Future<String> Function(Map<String, Object?> arguments) handler;
  @override
  Map<String, Object?> get parameters => const {'type': 'object'};
  final List<Map<String, Object?>> calls = [];

  @override
  String get description => 'Fake $name';

  @override
  Future<String> call(Map<String, Object?> arguments) {
    calls.add(arguments);
    return handler(arguments);
  }
}

Map<String, Object?> _toolCall(String id, String name, Object arguments) => {
      'id': id,
      'type': 'function',
      'function': {'name': name, 'arguments': jsonEncode(arguments)},
    };

Map<String, Object?> _replyWithTools(List<Map<String, Object?>> calls) => {
      'role': 'assistant',
      'content': 'Working on it.',
      'tool_calls': calls,
    };

Map<String, Object?> _reply(String text) => {
      'role': 'assistant',
      'content': text,
    };

List<Map<String, Object?>> _snapshot(List<Map<String, Object?>> messages) =>
    (jsonDecode(jsonEncode(messages)) as List)
        .cast<Map<String, Object?>>();

void main() {
  test('returns model answer directly when no tools are called', () async {
    var calls = 0;
    final runner = AgentRunner(tools: const []);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: [
        {'role': 'user', 'content': 'hi'}
      ],
      callModel: (messages, {required allowTools, onText}) async {
        calls++;
        expect(allowTools, false);
        expect(messages.first['role'], 'system');
        return _reply('hello');
      },
    );
    expect(reply, 'hello');
    expect(calls, 1);
  });

  test('executes tool call and feeds result back to the model', () async {
    final seenRequests = <List<Map<String, Object?>>>[];
    final allowFlags = <bool>[];
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: [
        {'role': 'user', 'content': 'echo hi'}
      ],
      callModel: (messages, {required allowTools, onText}) async {
        seenRequests.add(_snapshot(messages));
        allowFlags.add(allowTools);
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'echo', {'text': 'hi'}),
          ]);
        }
        return _reply('done');
      },
    );

    expect(reply, 'done');
    expect(echo.calls, [
      {'text': 'hi'}
    ]);
    expect(allowFlags, [true, true]);
    final second = seenRequests[1];
    expect(second.map((m) => m['role']), ['system', 'user', 'assistant', 'tool']);
    final assistant = second[2];
    expect((assistant['tool_calls'] as List), hasLength(1));
    final toolMessage = second[3];
    expect(toolMessage['tool_call_id'], 'c1');
    expect(toolMessage['content'], jsonEncode({'text': 'hi'}));
  });

  test('runs read tool calls concurrently and preserves tool message order', () async {
    final order = <String>[];
    final first = _FakeTool('first', (args) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      order.add('first');
      return 'one';
    });
    final second = _FakeTool('second', (args) async {
      order.add('second');
      return 'two';
    });
    var step = 0;
    final runner = AgentRunner(tools: [first, second]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'first', {}),
            _toolCall('c2', 'second', {}),
          ]);
        }
        final toolMessages = messages.where((m) => m['role'] == 'tool').toList();
        expect(toolMessages.map((m) => m['tool_call_id']), ['c1', 'c2']);
        expect(toolMessages.map((m) => m['content']), ['one', 'two']);
        return _reply('both done');
      },
    );
    expect(reply, 'both done');
    expect(order, ['second', 'first']);
  });

  test('tool errors become tool messages and the loop continues', () async {
    final failing = _FakeTool('failing', (args) async => throw StateError('boom'));
    final slow = _FakeTool('slow', (args) async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      return 'late';
    });
    var step = 0;
    final runner = AgentRunner(
      tools: [failing, slow],
      toolTimeout: const Duration(milliseconds: 20),
    );
    final seen = <Map<String, Object?>>[];

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'missing', {}),
            _toolCall('c2', 'failing', {}),
            {
              'id': 'c3',
              'type': 'function',
              'function': {'name': 'slow', 'arguments': '{not json'},
            },
            _toolCall('c4', 'slow', {}),
          ]);
        }
        for (final m in messages) {
          if (m['role'] == 'tool') seen.add(Map.of(m));
        }
        return _reply('recovered');
      },
    );

    expect(reply, 'recovered');
    expect(seen.map((m) => m['tool_call_id']), ['c1', 'c2', 'c3', 'c4']);
    expect(seen[0]['content'], contains('Unknown tool'));
    expect(seen[1]['content'], contains('failed'));
    expect(seen[2]['content'], contains('not valid JSON'));
    expect(seen[3]['content'], contains('timed out'));
  });

  test('forces a final no-tools answer after maxToolRounds', () async {
    final echo = _FakeTool('echo', (args) async => 'ok');
    final allowFlags = <bool>[];
    var step = 0;
    final runner = AgentRunner(tools: [echo], maxToolRounds: 1);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        allowFlags.add(allowTools);
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'echo', {}),
          ]);
        }
        expect(allowTools, false);
        return _reply('final summary');
      },
    );
    expect(reply, 'final summary');
    expect(allowFlags, [true, false]);
  });

  test('caps total tool calls and still produces a final answer', () async {
    final echo = _FakeTool('echo', (args) async => 'ok');
    final allowFlags = <bool>[];
    final toolContents = <String>[];
    var step = 0;
    final runner = AgentRunner(tools: [echo], maxToolCalls: 1);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        allowFlags.add(allowTools);
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'echo', {}),
            _toolCall('c2', 'echo', {}),
          ]);
        }
        for (final m in messages) {
          if (m['role'] == 'tool') toolContents.add(m['content'] as String);
        }
        return _reply('capped answer');
      },
    );
    expect(reply, 'capped answer');
    expect(allowFlags, [true, false]);
    expect(echo.calls, hasLength(1));
    expect(toolContents, hasLength(2));
    expect(toolContents[1], contains('limit reached'));
  });

  test('truncates oversized tool results', () async {
    final big = _FakeTool('big', (args) async => 'x' * 100);
    var step = 0;
    String? content;
    final runner = AgentRunner(tools: [big], maxToolResultChars: 10);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'big', {}),
          ]);
        }
        content = messages.last['content'] as String;
        return _reply('ok');
      },
    );
    expect(reply, 'ok');
    expect(content, '${'x' * 10}\n…[truncated]');
  });

  test('caps accumulated tool result context across calls', () async {
    final big = _FakeTool('big', (args) async => 'x' * 100);
    final toolContents = <String>[];
    var step = 0;
    final runner = AgentRunner(
      tools: [big],
      maxToolRounds: 2,
      maxToolResultChars: 100,
      maxTotalToolResultChars: 10,
    );
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'big', {}),
            _toolCall('c2', 'big', {}),
          ]);
        }
        for (final message in messages) {
          if (message['role'] == 'tool') {
            toolContents.add(message['content'] as String);
          }
        }
        return _reply('ok');
      },
    );
    expect(reply, 'ok');
    expect(toolContents, hasLength(2));
    expect(
      toolContents[0],
      startsWith('${'x' * 10}\n…[truncated]'),
    );
    expect(toolContents[1], contains('context budget reached'));
  });

  test('applies per-result cap without dividing total across calls', () async {
    final big = _FakeTool('big', (args) async => 'x' * 100);
    final toolContents = <String>[];
    var step = 0;
    final runner = AgentRunner(
      tools: [big],
      maxToolResultChars: 10,
      maxTotalToolResultChars: 1000,
    );
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'big', {}),
            _toolCall('c2', 'big', {}),
          ]);
        }
        for (final message in messages) {
          if (message['role'] == 'tool') {
            toolContents.add(message['content'] as String);
          }
        }
        return _reply('ok');
      },
    );
    expect(reply, 'ok');
    expect(toolContents, hasLength(2));
    for (final content in toolContents) {
      expect(content, startsWith('${'x' * 10}\n…[truncated]'));
    }
  });

  test('truncates query_data JSON by dropping whole trailing rows', () async {
    final rows = [
      ['1', 'alpha'],
      ['2', 'beta'],
      ['3', 'gamma'],
    ];
    final payload = jsonEncode({
      'columns': ['id', 'name'],
      'rows': rows,
      'rowCount': rows.length,
      'truncated': false,
    });
    final oneRow = jsonEncode({
      'columns': ['id', 'name'],
      'rows': [rows.first],
      'rowCount': 1,
      'truncated': true,
    });
    final limit = oneRow.length + 1;
    expect(payload.length, greaterThan(limit));
    final query = _FakeTool('query_data', (args) async => payload);
    var step = 0;
    String? toolContent;
    final runner = AgentRunner(tools: [query], maxToolResultChars: limit);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'query_data', {'sql': 'select 1'}),
          ]);
        }
        toolContent = messages.last['content'] as String;
        return _reply('ok');
      },
    );
    expect(reply, 'ok');
    final decoded = jsonDecode(toolContent!) as Map<String, Object?>;
    final decodedRows = decoded['rows'] as List;
    expect(decoded['truncated'], true);
    expect(decodedRows, isNotEmpty);
    expect(decodedRows.length, lessThan(rows.length));
    expect(decoded['rowCount'], decodedRows.length);
    expect(decodedRows, rows.take(decodedRows.length).toList());
    expect(toolContent!.length, lessThanOrEqualTo(limit));
  });

  test('preserves reasoning_content on assistant tool-call messages', () async {
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    List<Map<String, Object?>>? secondRequest;
    final runner = AgentRunner(tools: [echo]);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return {
            ..._replyWithTools([
              _toolCall('c1', 'echo', {'text': 'hi'}),
            ]),
            'reasoning_content': 'first plan',
          };
        }
        secondRequest = _snapshot(messages);
        return _reply('done');
      },
    );
    expect(reply, 'done');
    final assistant = secondRequest!
        .firstWhere((message) => message['role'] == 'assistant');
    expect(assistant['reasoning_content'], 'first plan');
  });

  test('truncates generic JSON tool results into valid JSON', () async {
    final tool = _FakeTool(
      'docs',
      (args) async => jsonEncode({
        'path': 'notes.md',
        'content': 'x' * 300,
        'offset': 0,
        'totalChars': 300,
        'truncated': false,
      }),
    );
    var step = 0;
    String? toolContent;
    final runner = AgentRunner(
      tools: [tool],
      maxToolRounds: 1,
      maxToolResultChars: 120,
    );
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'docs', {'op': 'read'}),
          ]);
        }
        toolContent = messages
            .firstWhere((message) => message['role'] == 'tool')['content']
            as String;
        return _reply('ok');
      },
    );
    expect(reply, 'ok');
    expect(toolContent, isNotNull);
    expect(toolContent!.length, lessThanOrEqualTo(120));
    final decoded = jsonDecode(toolContent!) as Map<String, Object?>;
    expect(decoded['path'], 'notes.md');
    expect(decoded['truncated'], true);
    expect(decoded['content'], isA<String>());
  });

  test('streamed length continuation matches the saved joined text', () async {
    final out = StringBuffer();
    var step = 0;
    final runner = AgentRunner(tools: const []);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      sink: ReplySink(onDelta: out.write),
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          onText?.call('Part one.');
          return {
            'role': 'assistant',
            'content': 'Part one.',
            '_finish_reason': 'length',
          };
        }
        onText?.call('Part two.');
        return {
          'role': 'assistant',
          'content': 'Part two.',
          '_finish_reason': 'stop',
        };
      },
    );
    expect(result.text, 'Part one. Part two.');
    expect(out.toString(), result.text);
  });

  test('accepts end_turn with content and function_call tool calls', () async {
    final warnings = <String>[];
    final runner = AgentRunner(tools: const [], onWarning: warnings.add);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async => {
        'role': 'assistant',
        'content': 'done',
        '_finish_reason': 'end_turn',
      },
    );
    expect(reply, 'done');
    expect(warnings, ['finish_reason=end_turn']);

    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final legacy = AgentRunner(tools: [echo]);
    final legacyReply = await legacy.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return {
            'role': 'assistant',
            'content': '',
            'function_call': {
              'name': 'echo',
              'arguments': jsonEncode({'text': 'hi'}),
            },
            '_finish_reason': 'function_call',
          };
        }
        return _reply('done');
      },
    );
    expect(legacyReply, 'done');
    expect(echo.calls, [
      {'text': 'hi'}
    ]);
  });

  test('unknown finish_reason with empty content fails clearly', () async {
    final runner = AgentRunner(tools: const []);
    await expectLater(
      runner.run(
        systemPrompt: 'sys',
        history: const [],
        callModel: (messages, {required allowTools, onText}) async => {
          'role': 'assistant',
          'content': '',
          '_finish_reason': 'insufficient_system_resource',
        },
      ),
      throwsA(
        isA<ReplyException>().having(
          (error) => error.message,
          'message',
          contains('stopped unexpectedly'),
        ),
      ),
    );
  });

  test('retries a length-truncated reply and concatenates continuation',
      () async {
    var step = 0;
    List<Map<String, Object?>>? secondRequest;
    final runner = AgentRunner(tools: const []);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return {
            'role': 'assistant',
            'content': 'Part one.',
            '_finish_reason': 'length',
          };
        }
        secondRequest = _snapshot(messages);
        return {
          'role': 'assistant',
          'content': ' Part two.',
          '_finish_reason': 'stop',
        };
      },
    );
    expect(reply, 'Part one. Part two.');
    expect(step, 2);
    expect(secondRequest!.last['role'], 'user');
    expect(secondRequest!.last['content'], contains('Continue'));
    expect(
      secondRequest!.any(
        (message) =>
            message['role'] == 'assistant' &&
            message['content'] == 'Part one.',
      ),
      isTrue,
    );
  });

  test('length-truncated tool calls are not executed before retry', () async {
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return {
            'role': 'assistant',
            'content': '',
            'tool_calls': [
              {
                'id': 'c1',
                'type': 'function',
                'function': {'name': 'echo', 'arguments': '{"text":'},
              },
            ],
            '_finish_reason': 'length',
          };
        }
        if (step == 2) {
          return _replyWithTools([
            _toolCall('c2', 'echo', {'text': 'ok'}),
          ]);
        }
        return _reply('done');
      },
    );
    expect(reply, 'done');
    expect(echo.calls, [
      {'text': 'ok'}
    ]);
    expect(step, 3);
  });

  test('fails clearly on content_filter finish_reason', () async {
    final runner = AgentRunner(tools: const []);
    await expectLater(
      runner.run(
        systemPrompt: 'sys',
        history: const [],
        callModel: (messages, {required allowTools, onText}) async => {
          'role': 'assistant',
          'content': '',
          '_finish_reason': 'content_filter',
        },
      ),
      throwsA(
        isA<ReplyException>().having(
          (error) => error.message,
          'message',
          contains('content filter'),
        ),
      ),
    );
  });

  test('retries an empty reply once while tools are allowed', () async {
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    List<Map<String, Object?>>? secondRequest;
    final runner = AgentRunner(tools: [echo]);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) return _reply('   ');
        secondRequest = _snapshot(messages);
        return _reply('recovered');
      },
    );
    expect(reply, 'recovered');
    expect(step, 2);
    expect(secondRequest!.last['role'], 'user');
    expect(secondRequest!.last['content'], contains('plain-text answer'));
  });

  test('throws on empty final reply and rejects duplicate tool names', () async {
    final runner = AgentRunner(tools: const []);
    expect(
      () => runner.run(
        systemPrompt: 'sys',
        history: const [],
        callModel: (messages, {required allowTools, onText}) async =>
            {'role': 'assistant', 'content': '   '},
      ),
      throwsA(isA<ReplyException>()),
    );
    final tool = _FakeTool('dup', (args) async => 'ok');
    expect(
      () => AgentRunner(tools: [tool, tool]),
      throwsArgumentError,
    );
  });
}
