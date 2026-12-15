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

final String _bar = String.fromCharCode(0xFF5C);

String _marker(String body) => '<${_bar}DSML$_bar $body>';

List<Map<String, Object?>> _snapshot(List<Map<String, Object?>> messages) =>
    (jsonDecode(jsonEncode(messages)) as List)
        .cast<Map<String, Object?>>();

void main() {
  test('runDetailed reports per-call stats, tool calls, usage and timings',
      () async {
    final seenRequests = <List<Map<String, Object?>>>[];
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);

    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: [
        {'role': 'user', 'content': 'echo hi'}
      ],
      callModel: (messages, {required allowTools, onText}) async {
        seenRequests.add(_snapshot(messages));
        step++;
        if (step == 1) {
          return {
            ..._replyWithTools([
              _toolCall('c1', 'echo', {'text': 'hi'}),
            ]),
            '_usage': {
              'prompt_tokens': 100,
              'completion_tokens': 10,
              'cached_prompt_tokens': 80,
              'reasoning_tokens': 2,
            },
          };
        }
        return {
          ..._reply('done'),
          '_usage': {
            'prompt_tokens': 150,
            'completion_tokens': 12,
            'cached_prompt_tokens': 120,
            'reasoning_tokens': 0,
          },
        };
      },
    );

    expect(result.text, 'done');
    expect(result.toolCallsUsed, 1);
    expect(result.toolCounts, {'echo': 1});
    expect(result.budgetExhausted, false);
    expect(result.totalMs, greaterThanOrEqualTo(0));
    expect(result.calls, hasLength(2));
    final first = result.calls[0];
    expect(first.round, 0);
    expect(first.attempt, 0);
    expect(first.allowTools, true);
    expect(first.toolCalls, 1);
    expect(first.promptTokens, 100);
    expect(first.completionTokens, 10);
    expect(first.cachedPromptTokens, 80);
    expect(first.reasoningTokens, 2);
    expect(first.firstTokenMs, isNull);
    expect(first.elapsedMs, greaterThanOrEqualTo(0));
    final second = result.calls[1];
    expect(second.round, 1);
    expect(second.attempt, 0);
    expect(second.allowTools, true);
    expect(second.toolCalls, 0);
    expect(second.promptTokens, 150);
    expect(second.completionTokens, 12);
    expect(second.cachedPromptTokens, 120);
    expect(second.reasoningTokens, 0);

    for (final request in seenRequests) {
      for (final message in request) {
        expect(message.containsKey('_usage'), isFalse);
      }
    }
    expect(seenRequests, hasLength(2));
  });

  test('usage parsing ignores missing and non-integer values', () async {
    final runner = AgentRunner(tools: const []);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async => {
        ..._reply('ok'),
        '_usage': {
          'prompt_tokens': 'nope',
          'completion_tokens': 7,
          'cached_prompt_tokens': null,
          'reasoning_tokens': true,
        },
      },
    );

    expect(result.calls.single.promptTokens, isNull);
    expect(result.calls.single.completionTokens, 7);
    expect(result.calls.single.cachedPromptTokens, isNull);
    expect(result.calls.single.reasoningTokens, isNull);
    expect(result.budgetExhausted, false);
  });

  test('budgetExhausted is true after the forced final no-tools round',
      () async {
    final echo = _FakeTool('echo', (args) async => 'ok');
    var step = 0;
    final runner = AgentRunner(tools: [echo], maxToolRounds: 1);

    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _replyWithTools([
            _toolCall('c1', 'echo', {'text': 'hi'}),
          ]);
        }
        expect(allowTools, false);
        return _reply('final');
      },
    );

    expect(result.text, 'final');
    expect(result.budgetExhausted, true);
    expect(result.calls, hasLength(2));
    expect(result.calls.last.allowTools, false);
  });

  test('malformed DSML retry adds a stats entry with attempt 1', () async {
    var step = 0;
    final runner = AgentRunner(tools: [_FakeTool('echo', (args) async => 'ok')]);

    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) return _reply('${_marker('calls')} broken');
        return _reply('recovered');
      },
    );

    expect(result.text, 'recovered');
    expect(result.calls, hasLength(2));
    expect(result.calls[0].round, 0);
    expect(result.calls[1].round, 0);
    expect(result.calls[0].attempt, 0);
    expect(result.calls[1].attempt, 1);
    expect(result.calls[0].toolCalls, 0);
    expect(result.calls[1].toolCalls, 0);
  });

  test('onRunFailed receives accumulated stats and thrown error', () async {
    var failed = 0;
    AgentRunResult? result;
    Object? failure;
    final runner = AgentRunner(
      tools: [_FakeTool('echo', (args) async => 'ok')],
      maxMalformedRetries: 0,
      onRunFailed: (value, error) {
        failed++;
        result = value;
        failure = error;
      },
    );

    await expectLater(
      runner.runDetailed(
        systemPrompt: 'sys',
        history: const [],
        callModel: (messages, {required allowTools, onText}) async =>
            _reply('${_marker('calls')} broken'),
      ),
      throwsA(isA<ReplyException>()),
    );

    expect(failed, 1);
    expect(failure, isA<ReplyException>());
    expect(result, isNotNull);
    expect(result!.calls, hasLength(1));
    expect(result!.calls.single.round, 0);
    expect(result!.calls.single.attempt, 0);
    expect(result!.calls.single.toolCalls, 0);
  });

  test('run still returns the same text as before', () async {
    final echo = _FakeTool('echo', (args) async => jsonEncode(args));
    var step = 0;
    final runner = AgentRunner(tools: [echo]);

    final reply = await runner.run(
      systemPrompt: 'sys',
      history: [
        {'role': 'user', 'content': 'echo hi'}
      ],
      callModel: (messages, {required allowTools, onText}) async {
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
  });
}
