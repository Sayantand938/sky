import 'dart:async';
import 'dart:convert';

import '../config.dart';
import '../domain/assistant_tool.dart';
import '../domain/pending_action.dart';
import '../domain/receipt_formatter.dart';
import '../domain/reply_engine.dart';

part 'agent_runner_loop.dart';
part 'agent_runner_dsml.dart';
part 'agent_runner_types.dart';

typedef AgentModelCall = Future<Map<String, Object?>> Function(
  List<Map<String, Object?>> messages, {
  required bool allowTools,
  void Function(String text)? onText,
});

class AgentCallStats {
  const AgentCallStats({
    required this.round,
    required this.attempt,
    required this.allowTools,
    required this.toolCalls,
    required this.elapsedMs,
    this.promptTokens,
    this.completionTokens,
    this.cachedPromptTokens,
    this.reasoningTokens,
    this.firstTokenMs,
  });

  final int round;
  final int attempt;
  final bool allowTools;
  final int toolCalls;
  final int elapsedMs;
  final int? promptTokens;
  final int? completionTokens;
  final int? cachedPromptTokens;
  final int? reasoningTokens;
  final int? firstTokenMs;
}

class AgentRunResult {
  const AgentRunResult({
    required this.text,
    required this.calls,
    required this.toolCallsUsed,
    required this.budgetExhausted,
    required this.totalMs,
    this.actions = const [],
  });

  final String text;
  final List<AgentCallStats> calls;
  final int toolCallsUsed;
  final bool budgetExhausted;
  final int totalMs;
  final List<ParkedAction> actions;
}

/// Runs a bounded model/tool loop: reads run concurrently, writes are barriers,
/// destructive calls are parked for UI confirmation, and writes-only turns with
/// no accompanying model text end with deterministic receipts instead of another
/// model call.
class AgentRunner {
  AgentRunner({
    required List<AssistantTool> tools,
    this.maxToolRounds = AppConfig.maxToolRounds,
    this.maxToolCalls = AppConfig.maxToolCalls,
    this.maxToolResultChars = AppConfig.maxToolResultChars,
    this.maxTotalToolResultChars = AppConfig.maxTotalToolResultChars,
    this.maxMalformedRetries = AppConfig.maxMalformedRetries,
    this.toolTimeout = AppConfig.toolTimeout,
    ActionParker? actionParker,
    ReceiptFormatter? receiptFormatter,
    void Function(AgentRunResult result, Object error)? onRunFailed,
  })  : assert(maxToolRounds >= 0),
        assert(maxToolCalls >= 0),
        assert(maxToolResultChars > 0),
        assert(maxTotalToolResultChars > 0),
        assert(maxMalformedRetries >= 0),
        _actionParker = actionParker,
        _onRunFailed = onRunFailed,
        _receiptFormatter = receiptFormatter ?? ReceiptFormatter(),
        _tools = List.unmodifiable(tools) {
    final seen = <String>{};
    for (final tool in _tools) {
      if (!seen.add(tool.name)) {
        throw ArgumentError('Duplicate tool name: ${tool.name}');
      }
    }
  }

  final int maxToolRounds;
  final int maxToolCalls;
  final int maxToolResultChars;
  final int maxTotalToolResultChars;
  final int maxMalformedRetries;
  final Duration toolTimeout;
  final ActionParker? _actionParker;
  final void Function(AgentRunResult result, Object error)? _onRunFailed;
  final ReceiptFormatter _receiptFormatter;
  final List<AssistantTool> _tools;

  Future<String> run({
    required String systemPrompt,
    required List<Map<String, Object?>> history,
    required AgentModelCall callModel,
    List<Map<String, Object?>> trailing = const [],
    ReplySink? sink,
  }) async =>
      (await runDetailed(
        systemPrompt: systemPrompt,
        history: history,
        callModel: callModel,
        trailing: trailing,
        sink: sink,
      ))
          .text;

  Future<AgentRunResult> runDetailed({
    required String systemPrompt,
    required List<Map<String, Object?>> history,
    required AgentModelCall callModel,
    List<Map<String, Object?>> trailing = const [],
    ReplySink? sink,
  }) =>
      _runAgentLoop(
        this,
        systemPrompt: systemPrompt,
        history: history,
        callModel: callModel,
        trailing: trailing,
        sink: sink,
      );

  Future<String> _executePrepared(_PreparedCall item) async {
    final tool = item.tool!;
    try {
      return await tool.call(item.arguments!).timeout(toolTimeout);
    } on TimeoutException {
      return jsonEncode({'error': 'Tool ${item.call.name} timed out.'});
    } on Object catch (error) {
      var message = error.toString();
      if (message.length > 300) message = message.substring(0, 300);
      return jsonEncode({
        'error': 'Tool ${item.call.name} failed: $message',
      });
    }
  }

  String _limitError() => jsonEncode({
        'error':
            'Tool call limit reached for this reply. Answer with the information you already have.',
      });

  _ParsedArguments _parseArguments(Object? rawArguments) {
    try {
      if (rawArguments == null) {
        return const _ParsedArguments.empty();
      } else if (rawArguments is Map) {
        return _ParsedArguments({
          for (final entry in rawArguments.entries)
            entry.key.toString(): entry.value,
        });
      } else if (rawArguments is String) {
        final trimmed = rawArguments.trim();
        final decoded =
            trimmed.isEmpty ? <String, Object?>{} : jsonDecode(trimmed);
        if (decoded is Map) {
          return _ParsedArguments({
            for (final entry in decoded.entries)
              entry.key.toString(): entry.value,
          });
        }
        return const _ParsedArguments.error(
          '{"error":"Tool arguments must be a JSON object."}',
        );
      }
      return const _ParsedArguments.error(
        '{"error":"Tool arguments must be a JSON object."}',
      );
    } on FormatException {
      return const _ParsedArguments.error(
        '{"error":"Tool arguments were not valid JSON."}',
      );
    }
  }

  String _truncate(String value, int limit) {
    if (value.length <= limit) return value;
    final jsonTruncated = _truncateJsonRows(value, limit);
    if (jsonTruncated != null) return jsonTruncated;
    return '${value.substring(0, limit)}\n…[truncated]';
  }

  String? _truncateJsonRows(String value, int limit) {
    Object? decoded;
    try {
      decoded = jsonDecode(value);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final rawRows = decoded['rows'];
    if (rawRows is! List) return null;
    final rows = List<Object?>.from(rawRows);
    final result = <String, Object?>{
      for (final entry in decoded.entries)
        entry.key.toString(): entry.value,
    };
    result['truncated'] = true;
    String encodeRows() {
      result['rows'] = rows;
      result['rowCount'] = rows.length;
      return jsonEncode(result);
    }

    var encoded = encodeRows();
    while (encoded.length > limit && rows.isNotEmpty) {
      rows.removeLast();
      encoded = encodeRows();
    }
    if (encoded.length > limit) return null;
    return encoded;
  }

  String _canonicalArgumentsJson(Map<String, Object?> arguments) {
    Object? canonical(Object? value) {
      if (value is Map) {
        final entries = value.entries
            .map((entry) =>
                MapEntry(entry.key.toString(), canonical(entry.value)))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
        return <String, Object?>{
          for (final entry in entries) entry.key: entry.value,
        };
      }
      if (value is List) {
        return [for (final item in value) canonical(item)];
      }
      return value;
    }

    return jsonEncode(canonical(arguments));
  }

  List<_ToolCall> _sanitizeToolCalls(Object? rawToolCalls) {
    if (rawToolCalls is! List) return const [];
    final calls = <_ToolCall>[];
    for (final rawCall in rawToolCalls) {
      if (rawCall is! Map) continue;
      final id = rawCall['id'];
      final function = rawCall['function'];
      if (id is! String || id.isEmpty || function is! Map) continue;
      final name = function['name'];
      if (name is! String || name.isEmpty) continue;
      final rawArguments = function['arguments'];
      final String arguments = rawArguments is String
          ? rawArguments
          : rawArguments == null
              ? '{}'
              : jsonEncode(rawArguments);
      calls.add(_ToolCall(id: id, name: name, arguments: arguments));
    }
    return calls;
  }
}
