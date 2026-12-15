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

Map<String, Object?> _reply(String text) => {
      'role': 'assistant',
      'content': text,
    };

Map<String, Object?> _replyWithTools(List<Map<String, Object?>> calls) => {
      'role': 'assistant',
      'content': 'Working on it.',
      'tool_calls': calls,
    };

final String _bar = String.fromCharCode(0xFF5C);

String _marker(String body) => '<${_bar}DSML$_bar $body>';

String _closingMarker(String body) => '</${_bar}DSML$_bar $body>';

String _dsmlCalls(String calls) =>
    [_marker('calls'), calls, _closingMarker('calls')].join('\n');

String _dsmlInvoke(String name, String params) => [
      _marker('invoke name="$name"'),
      params,
      _closingMarker('invoke'),
    ].join('\n');

String _dsmlParam(String name, String value, {bool isString = true}) {
  final flag = isString ? 'true' : 'false';
  return [
    _marker('parameter name="$name" string="$flag"'),
    value,
    _closingMarker('parameter'),
  ].join();
}

void main() {
  test('parses raw DSML tool call markup from model content', () async {
    final seenRequests = <List<Map<String, Object?>>>[];
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: [
        {'role': 'user', 'content': 'echo hi'}
      ],
      callModel: (messages, {required allowTools, onText}) async {
        seenRequests.add(
          (jsonDecode(jsonEncode(messages)) as List).cast<Map<String, Object?>>(),
        );
        step++;
        if (step == 1) {
          return _reply(_dsmlCalls(
            _dsmlInvoke('echo', _dsmlParam('text', 'hi')),
          ));
        }
        return _reply('done');
      },
    );

    expect(reply, 'done');
    expect(echo.calls, [
      {'text': 'hi'}
    ]);
    final second = seenRequests[1];
    expect(second.map((m) => m['role']), ['system', 'user', 'assistant', 'tool']);
    final assistant = second[2];
    expect(assistant['content'], '');
    final toolCalls = assistant['tool_calls'] as List;
    expect(toolCalls, hasLength(1));
    final call = toolCalls.single as Map;
    expect(call['id'], 'dsml_0_1');
    expect((call['function'] as Map)['name'], 'echo');
    expect((call['function'] as Map)['arguments'], '{"text":"hi"}');
    expect(second[3]['tool_call_id'], 'dsml_0_1');
    expect(second[3]['content'], '{"text":"hi"}');
  });

  test('parses multiple DSML calls and non-string parameters', () async {
    final first = _FakeTool('first', (args) async => jsonEncode(args));
    final second = _FakeTool('second', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [first, second]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _reply(_dsmlCalls([
            _dsmlInvoke('first', _dsmlParam('text', 'a')),
            _dsmlInvoke('second', _dsmlParam('count', '3', isString: false)),
          ].join('\n')));
        }
        return _reply('done');
      },
    );

    expect(reply, 'done');
    expect(first.calls, [
      {'text': 'a'}
    ]);
    expect(second.calls, [
      {'count': 3}
    ]);
  });

  test('retries unreadable DSML markup with a correction and recovers',
      () async {
    var step = 0;
    List<Map<String, Object?>>? secondRequest;
    final runner = AgentRunner(tools: [_FakeTool('echo', (args) async => 'ok')]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) return _reply('${_marker('calls')} broken');
        secondRequest = messages;
        return _reply('recovered');
      },
    );

    expect(reply, 'recovered');
    expect(step, 2);
    final correction = secondRequest!.last;
    expect(correction['role'], 'user');
    expect(correction['content'], contains('valid tool call'));
  });

  test('does not repeat an identical correction message on repeated retries',
      () async {
    var step = 0;
    List<Map<String, Object?>>? thirdRequest;
    final runner = AgentRunner(tools: [_FakeTool('echo', (args) async => 'ok')]);
    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) return _reply('${_marker('calls')} broken');
        if (step == 2) return _reply('${_marker('calls')} still broken');
        thirdRequest = [
          for (final message in messages) Map<String, Object?>.of(message),
        ];
        return _reply('recovered');
      },
    );
    expect(reply, 'recovered');
    expect(step, 3);
    final corrections = thirdRequest!
        .where((message) => message['role'] == 'user')
        .toList();
    expect(corrections, hasLength(1));
    expect(
      thirdRequest!.where((message) => message['role'] == 'system'),
      hasLength(1),
    );
  });

  test('forced final DSML-only answer falls back instead of failing', () async {
    final echo = _FakeTool('echo', (args) async => 'ok');
    var step = 0;
    final runner = AgentRunner(
      tools: [echo],
      maxToolRounds: 1,
      maxMalformedRetries: 0,
    );

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            {
              'id': 'c1',
              'type': 'function',
              'function': {'name': 'echo', 'arguments': '{}'},
            },
          ]);
        }
        return _reply(_dsmlCalls(_dsmlInvoke('echo', _dsmlParam('text', 'x'))));
      },
    );

    expect(step, 2);
    expect(reply, contains('reached the tool limit'));
    expect(reply, isNot(contains('DSML')));
  });

  test('parses DSML markup without whitespace after the marker', () async {
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);
    final compact = _dsmlCalls(
      _dsmlInvoke('echo', _dsmlParam('text', 'hi')),
    ).replaceAll('$_bar' 'DSML' '$_bar ', '$_bar' 'DSML' '$_bar');

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) return _reply(compact);
        return _reply('done');
      },
    );

    expect(reply, 'done');
    expect(echo.calls, [
      {'text': 'hi'}
    ]);
  });

  test('forced final DSML is stripped instead of failing', () async {
    final echo = _FakeTool('echo', (args) async => 'ok');
    var step = 0;
    final runner = AgentRunner(tools: [echo], maxToolRounds: 1);
    final allowFlags = <bool>[];

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        allowFlags.add(allowTools);
        step++;
        if (step == 1) {
          return _replyWithTools([
            {
              'id': 'c1',
              'type': 'function',
              'function': {'name': 'echo', 'arguments': '{}'},
            },
          ]);
        }
        return _reply(
          '${_dsmlCalls(_dsmlInvoke('echo', _dsmlParam('text', 'x')))}'
          '\nFinal answer from gathered data.',
        );
      },
    );

    expect(reply, 'Final answer from gathered data.');
    expect(allowFlags, [true, false]);
    expect(echo.calls, hasLength(1));
  });

  test('fails cleanly when DSML retries are exhausted', () async {
    final runner = AgentRunner(
      tools: [_FakeTool('echo', (args) async => 'ok')],
      maxMalformedRetries: 1,
    );
    var step = 0;

    await expectLater(
      runner.run(
        systemPrompt: 'sys',
        history: const [],
        callModel: (messages, {required allowTools, onText}) async {
          step++;
          return _reply('${_marker('calls')} broken');
        },
      ),
      throwsA(isA<ReplyException>()),
    );
    expect(step, 2);
  });
}
