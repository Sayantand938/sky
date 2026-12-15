import 'dart:async';
import 'dart:convert';

import 'package:sky_server/src/application/agent_runner.dart';
import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/pending_action.dart';
import 'package:sky_server/src/domain/receipt_formatter.dart';
import 'package:test/test.dart';

class _PolicyTool implements OperationTool {
  _PolicyTool(this.name, this.effect, this.handler);

  @override
  final String name;
  final ToolEffect effect;
  final Future<String> Function(Map<String, Object?> args) handler;
  final List<Map<String, Object?>> calls = [];

  @override
  String get description => 'Policy tool $name';

  @override
  Map<String, Object?> get parameters => const {'type': 'object'};

  @override
  ToolEffect effectOf(Map<String, Object?> arguments) => effect;

  @override
  Future<String> call(Map<String, Object?> arguments) {
    calls.add(arguments);
    return handler(arguments);
  }
}

class _Parker implements ActionParker {
  int parks = 0;

  @override
  Future<ParkedAction> park(
    String tool,
    Map<String, Object?> arguments,
  ) async {
    parks++;
    return ParkedAction(
      id: 'action_$parks',
      tool: tool,
      arguments: arguments,
      summary: 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
      expiresAt: DateTime.utc(2026, 12, 15, 13, 20),
    );
  }
}

Map<String, Object?> _toolCall(String id, String name, Object args) => {
      'id': id,
      'type': 'function',
      'function': {'name': name, 'arguments': jsonEncode(args)},
    };

Map<String, Object?> _toolsReply(
  List<Map<String, Object?>> calls, {
  String content = '',
}) =>
    {
      'role': 'assistant',
      'content': content,
      'tool_calls': calls,
    };

Map<String, Object?> _reply(String text) => {
      'role': 'assistant',
      'content': text,
    };

void main() {
  final now = DateTime(2026, 12, 15, 13, 5);

  test('reads-only turn uses 2 model calls', () async {
    final read = _PolicyTool('finance', ToolEffect.read, (_) async => '{"rows":[]}');
    var step = 0;
    final runner = AgentRunner(tools: [read]);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _toolsReply([_toolCall('c1', 'finance', {'op': 'list'})]);
        }
        return _reply('answer');
      },
    );
    expect(result.text, 'answer');
    expect(result.calls, hasLength(2));
    expect(result.toolCallsUsed, 1);
  });

  test('write-only turn returns a receipt after one model call', () async {
    final writeTx = {
      'id': 'txn_1',
      'type': 'expense',
      'amountMinor': 25050,
      'category': 'Food',
      'occurredAt': now.toUtc().toIso8601String(),
    };
    final write = _PolicyTool(
      'finance',
      ToolEffect.write,
      (_) async => jsonEncode({'transaction': writeTx}),
    );
    var calls = 0;
    final runner = AgentRunner(
      tools: [write],
      receiptFormatter: ReceiptFormatter(now: () => now),
    );
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        calls++;
        return _toolsReply([
          _toolCall('c1', 'finance', {
            'op': 'record_expense',
            'amountMinor': 25050,
            'category': 'Food',
          }),
        ]);
      },
    );
    expect(calls, 1);
    expect(result.calls, hasLength(1));
    expect(result.text, startsWith('Recorded **₹250.50** expense · Food'));
    expect(write.calls, hasLength(1));
    expect(result.actions, isEmpty);
  });

  test('write with model text continues the loop for compound requests',
      () async {
    final write = _PolicyTool(
      'write',
      ToolEffect.write,
      (_) async => jsonEncode({
        'transaction': {
          'id': 'txn_1',
          'type': 'expense',
          'amountMinor': 25050,
          'category': 'Food',
          'occurredAt': now.toUtc().toIso8601String(),
        },
      }),
    );
    final read = _PolicyTool(
      'read',
      ToolEffect.read,
      (_) async => jsonEncode({'totalMinor': 25050}),
    );
    final seenRoles = <List<Object?>>[];
    var step = 0;
    final runner = AgentRunner(
      tools: [write, read],
      receiptFormatter: ReceiptFormatter(now: () => now),
    );
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        seenRoles.add(messages.map((m) => m['role']).toList());
        if (step == 1) {
          return _toolsReply(
            [_toolCall('c1', 'write', {'op': 'record_expense'})],
            content: 'Adding the expense now.',
          );
        }
        if (step == 2) {
          final tool = messages.lastWhere((m) => m['role'] == 'tool');
          expect(tool['content'], contains('txn_1'));
          return _toolsReply(
            [_toolCall('c2', 'read', {'op': 'summarize'})],
            content: 'Now checking the total.',
          );
        }
        final tools = messages.where((m) => m['role'] == 'tool').toList();
        expect(tools, hasLength(2));
        expect(tools.last['content'], contains('25050'));
        return _reply('Your total is ₹250.50.');
      },
    );
    expect(step, 3);
    expect(seenRoles[1], ['system', 'assistant', 'tool']);
    expect(result.text, 'Your total is ₹250.50.');
    expect(write.calls, hasLength(1));
    expect(read.calls, hasLength(1));
  });

  test('deduplicates parked destructive actions within one run', () async {
    final del = _PolicyTool(
      'finance',
      ToolEffect.destructive,
      (_) async => '{"deleted":"txn_1"}',
    );
    final parker = _Parker();
    var step = 0;
    final requests = <List<Map<String, Object?>>>[];
    final runner = AgentRunner(tools: [del], actionParker: parker);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        requests.add([
          for (final message in messages) Map<String, Object?>.of(message),
        ]);
        if (step == 1) {
          return _toolsReply(
            [
              _toolCall('c1', 'finance', {'op': 'delete', 'id': 'txn_1'}),
            ],
            content: 'Preparing deletion.',
          );
        }
        if (step == 2) {
          return _toolsReply(
            [
              _toolCall('c2', 'finance', {'id': 'txn_1', 'op': 'delete'}),
            ],
            content: 'Confirming the same deletion.',
          );
        }
        return _reply('Waiting for confirmation.');
      },
    );
    expect(step, 3);
    expect(parker.parks, 1);
    expect(result.actions, hasLength(1));
    expect(result.actions.single.id, 'action_1');
    final firstTool = requests[1]
        .lastWhere((message) => message['role'] == 'tool');
    final secondTool = requests[2]
        .lastWhere((message) => message['role'] == 'tool');
    final firstPayload =
        jsonDecode(firstTool['content'] as String) as Map<String, Object?>;
    final secondPayload =
        jsonDecode(secondTool['content'] as String) as Map<String, Object?>;
    expect(secondPayload['status'], 'pending_confirmation');
    expect(secondPayload['actionId'], firstPayload['actionId']);
    expect(secondPayload['summary'], firstPayload['summary']);
  });

  test('destructive-only turn parks without executing the tool', () async {
    final del = _PolicyTool(
      'finance',
      ToolEffect.destructive,
      (_) async => '{"deleted":"txn_1"}',
    );
    final parker = _Parker();
    var calls = 0;
    final runner = AgentRunner(tools: [del], actionParker: parker);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        calls++;
        return _toolsReply([
          _toolCall('c1', 'finance', {'op': 'delete', 'id': 'txn_1'}),
        ]);
      },
    );
    expect(calls, 1);
    expect(del.calls, isEmpty);
    expect(parker.parks, 1);
    expect(result.actions, hasLength(1));
    expect(result.actions.single.id, 'action_1');
    expect(result.text, contains('Use **Confirm** below.'));
  });

  test('mixed reads run concurrently, writes are barriers, order preserved',
      () async {
    final events = <String>[];
    final readAStarted = Completer<void>();
    final readBStarted = Completer<void>();
    final gate = Completer<void>();
    final readA = _PolicyTool('readA', ToolEffect.read, (_) async {
      events.add('readA:start');
      readAStarted.complete();
      await gate.future;
      events.add('readA:end');
      return 'A';
    });
    final readB = _PolicyTool('readB', ToolEffect.read, (_) async {
      events.add('readB:start');
      readBStarted.complete();
      await gate.future;
      events.add('readB:end');
      return 'B';
    });
    final write = _PolicyTool('finance', ToolEffect.write, (_) async {
      events.add('write:start');
      expect(gate.isCompleted, isTrue);
      events.add('write:end');
      return jsonEncode({
        'transaction': {
          'id': 'txn_1',
          'type': 'expense',
          'amountMinor': 100,
          'occurredAt': now.toUtc().toIso8601String(),
        },
      });
    });
    var step = 0;
    final toolMessages = <Map<String, Object?>>[];
    final runner = AgentRunner(
      tools: [readA, readB, write],
      receiptFormatter: ReceiptFormatter(now: () => now),
    );
    final future = runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        if (step == 1) {
          return _toolsReply([
            _toolCall('c1', 'readA', {}),
            _toolCall('c2', 'readB', {}),
            _toolCall('c3', 'finance', {'op': 'record_expense'}),
          ]);
        }
        toolMessages.addAll(
          messages.where((m) => m['role'] == 'tool').cast<Map<String, Object?>>(),
        );
        return _reply('done');
      },
    );
    await Future.wait([readAStarted.future, readBStarted.future]);
    gate.complete();
    final result = await future;
    expect(result.text, 'done');
    expect(events.indexOf('write:start'), greaterThan(events.indexOf('readA:end')));
    expect(events.indexOf('write:start'), greaterThan(events.indexOf('readB:end')));
    expect(
      toolMessages.map((m) => m['tool_call_id']),
      ['c1', 'c2', 'c3'],
    );
    expect(toolMessages.map((m) => m['content']), ['A', 'B', isNotEmpty]);
  });

  test('third tool round is a forced final no-tools call', () async {
    final read = _PolicyTool('finance', ToolEffect.read, (_) async => 'ok');
    final allowFlags = <bool>[];
    var step = 0;
    final runner = AgentRunner(tools: [read], maxToolRounds: 2);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        allowFlags.add(allowTools);
        step++;
        if (!allowTools) return _reply('forced final');
        return _toolsReply([
          _toolCall('c$step', 'finance', {'op': 'list'}),
        ]);
      },
    );
    expect(result.text, 'forced final');
    expect(allowFlags, [true, true, false]);
    expect(result.budgetExhausted, true);
    expect(result.calls, hasLength(3));
  });

  test('DSML-parsed write uses receipt policy', () async {
    final bar = String.fromCharCode(0xFF5C);
    String open(String body) => '<${bar}DSML$bar $body>';
    final write = _PolicyTool('finance', ToolEffect.write, (_) async {
      return jsonEncode({
        'transaction': {
          'id': 'txn_1',
          'type': 'expense',
          'amountMinor': 25050,
          'category': 'Food',
          'occurredAt': now.toUtc().toIso8601String(),
        },
      });
    });
    var step = 0;
    final runner = AgentRunner(
      tools: [write],
      receiptFormatter: ReceiptFormatter(now: () => now),
    );
    String close(String body) => '</${bar}DSML$bar $body>';
    final content = [
      open('calls'),
      [
        open('invoke name="finance"'),
        [
          '${open('parameter name="op" string="true"')}record_expense${close('parameter')}',
          '${open('parameter name="amountMinor" string="false"')}25050${close('parameter')}',
          '${open('parameter name="category" string="true"')}Food${close('parameter')}',
        ].join('\n'),
        close('invoke'),
      ].join('\n'),
      close('calls'),
    ].join('\n');
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async {
        step++;
        return _reply(content);
      },
    );
    expect(step, 1);
    expect(result.text, startsWith('Recorded **₹250.50** expense'));
    expect(write.calls.single['op'], 'record_expense');
    expect(write.calls.single['amountMinor'], 25050);
  });

  test('destructive call without parker returns an error result', () async {
    final del = _PolicyTool(
      'finance',
      ToolEffect.destructive,
      (_) async => '{"deleted":"x"}',
    );
    final runner = AgentRunner(tools: [del]);
    final result = await runner.runDetailed(
      systemPrompt: 'sys',
      history: const [],
      callModel: (messages, {required allowTools, onText}) async =>
          _toolsReply([_toolCall('c1', 'finance', {'op': 'delete'})]),
    );
    expect(del.calls, isEmpty);
    expect(
      result.text,
      contains('Destructive operations need user confirmation'),
    );
    expect(result.actions, isEmpty);
  });
}
