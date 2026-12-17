import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../application/agent_runner.dart';
import '../domain/config.dart';
import '../domain/assistant_tool.dart';
import '../domain/chat_message.dart';
import '../domain/context_snapshot.dart';
import '../domain/pending_action.dart';
import '../domain/receipt_formatter.dart';
import '../domain/reply_engine.dart';
import '../domain/settings.dart';

part 'engine_support.dart';
part 'engine_streaming.dart';
part 'engine_transport.dart';

const bool _contextAsTrailingSystem = true;

class OpenCodeGoReplyEngine implements ReplyEngine {
  OpenCodeGoReplyEngine({
    String? baseUrl,
    DateTime Function()? now,
    List<AssistantTool> tools = const [],
    void Function(String)? log,
    String? schemaSummary,
    Future<ContextSnapshot> Function()? snapshot,
    ActionParker? actionParker,
    bool? contextAsTrailingSystem,
  })  : _tools = List.unmodifiable(tools),
        _support = _EngineSupport(
          now: now ?? DateTime.now,
          tools: List.unmodifiable(tools),
          schemaSummary: schemaSummary?.trim() ?? '',
          snapshot: snapshot,
          trailingSystem: contextAsTrailingSystem ?? _contextAsTrailingSystem,
          log: log ?? ((line) => stdout.writeln(line)),
        ),
        _transport = _EngineTransport(
          baseUrl: baseUrl,
          now: now ?? DateTime.now,
        ) {
    _runner = AgentRunner(
      tools: _tools,
      actionParker: actionParker,
      receiptFormatter: ReceiptFormatter(now: _support.now),
      onRunFailed: (result, error) {
        _support.log(_support.formatRunLog(result, error: error));
      },
      onWarning: _support.log,
    );
  }

  final List<AssistantTool> _tools;
  final _EngineSupport _support;
  final _EngineTransport _transport;
  late final AgentRunner _runner;

  Future<void> close() => _transport.close();

  @override
  Future<ReplyResult> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
    ReplySink? sink,
  }) async {
    final chosenModel = (model == null || model.trim().isEmpty)
        ? ReplyEngine.defaultModel
        : model.trim();
    final history = messages.length > AppConfig.historyWindow
        ? messages.sublist(messages.length - AppConfig.historyWindow)
        : messages;
    var historyMessages = [
      for (final message in history)
        {
          'role': message.role == MessageRole.user ? 'user' : 'assistant',
          'content': message.text,
        },
    ];
    final context = await _support.trailingContext();
    final trailing = _support.trailingSystem
        ? <Map<String, Object?>>[
            {'role': 'system', 'content': context},
          ]
        : <Map<String, Object?>>[];
    if (!_support.trailingSystem) {
      historyMessages = [...historyMessages];
      for (var i = historyMessages.length - 1; i >= 0; i--) {
        if (historyMessages[i]['role'] == 'user') {
          final text = historyMessages[i]['content'] as String;
          historyMessages[i] = {
            ...historyMessages[i],
            'content': '[Context]\n$context\n\n$text',
          };
          break;
        }
      }
    }
    final result = await _runner.runDetailed(
      systemPrompt: _support.staticPrompt,
      history: historyMessages,
      trailing: trailing,
      sink: sink,
      callModel: (conversation, {required allowTools, onText}) async {
        final stream = onText != null;
        final effort = ChatModel.fromId(chosenModel)?.effort;
        final payload = <String, Object?>{
          'model': chosenModel,
          if (effort != null) 'reasoning_effort': effort,
          'messages': conversation,
          'stream': stream,
          if (stream) 'stream_options': {'include_usage': true},
          if (_tools.isNotEmpty && allowTools) ...{
            'tools': _support.toolSchemas,
            'tool_choice': 'auto',
          },
        };
        return _transport.modelCall(payload, apiKey: apiKey, onText: onText);
      },
    );
    _support.log(_support.formatRunLog(result));
    return ReplyResult(
      result.text,
      actions: List.unmodifiable(result.actions),
    );
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) =>
      _transport.listModels(apiKey: apiKey);
}
