import 'dart:convert';

import 'package:sky_server/src/application/agent_runner.dart';
import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:test/test.dart';

class _FakeTool implements AssistantTool {
  _FakeTool(this.name, this.handler);
  @override
  final String name;
  final Future<String> Function(Map<String, Object?>) handler;
  @override
  String get description => 'Fake $name';
  @override
  Map<String, Object?> get parameters => const {'type': 'object'};
  @override
  Future<String> call(Map<String, Object?> arguments) => handler(arguments);
}

class _TextSink {
  final deltas = <String>[];
  int resets = 0;
  String text = '';

  ReplySink get sink => ReplySink(
        onDelta: (delta) {
          deltas.add(delta);
          text += delta;
        },
        onReset: () {
          resets++;
          text = '';
        },
      );
}

final String _bar = String.fromCharCode(0xFF5C);

Map<String, Object?> _reply(String text) => {
      'role': 'assistant',
      'content': text,
    };

void main() {
  test('DSML mid-stream emits reset, never leaks markup, and retries',
      () async {
    final tool = _FakeTool('finance', (_) async => '{}');
    final out = _TextSink();
    var step = 0;
    final runner = AgentRunner(tools: [tool]);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      sink: out.sink,
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          onText?.call('some visible ');
          onText?.call('<${_bar}DS');
          onText?.call('ML$_bar broken');
          return _reply('<${_bar}DSML$_bar calls> broken');
        }
        onText?.call('recovered');
        return _reply('recovered');
      },
    );
    expect(result.text, 'recovered');
    expect(step, 2);
    expect(out.resets, greaterThanOrEqualTo(1));
    expect(out.text, 'recovered');
    expect(out.deltas.join(), isNot(contains('｜DSML｜')));
    expect(result.calls[0].attempt, 0);
    expect(result.calls[1].attempt, 1);
    expect(result.calls.last.firstTokenMs, isNotNull);
  });

  test('tool-call round text is reset before the next call streams',
      () async {
    final tool = _FakeTool(
      'finance',
      (_) async => jsonEncode({'rows': []}),
    );
    final out = _TextSink();
    var step = 0;
    final runner = AgentRunner(tools: [tool]);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      sink: out.sink,
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          onText?.call('Working on it');
          return {
            'role': 'assistant',
            'content': 'Working on it',
            'tool_calls': [
              {
                'id': 'c1',
                'type': 'function',
                'function': {
                  'name': 'finance',
                  'arguments': jsonEncode({'op': 'list'}),
                },
              },
            ],
          };
        }
        onText?.call('Final answer');
        return _reply('Final answer');
      },
    );
    expect(result.text, 'Final answer');
    expect(out.resets, greaterThanOrEqualTo(1));
    expect(out.text, 'Final answer');
  });
}
