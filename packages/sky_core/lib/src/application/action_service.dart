import 'dart:async';
import 'dart:convert';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';
import '../domain/chat_message.dart';
import '../domain/pending_action.dart';
import '../domain/receipt_formatter.dart';
import '../domain/repositories.dart';
import 'action_response.dart';
import 'api_failure.dart';

class ActionService {
  ActionService({
    required PendingActionRepository actions,
    required ChatRepository messages,
    required List<AssistantTool> tools,
    DateTime Function()? now,
    Duration toolTimeout = AppConfig.toolTimeout,
    ReceiptFormatter? formatter,
  })  : _actions = actions,
        _messages = messages,
        _toolsByName = {for (final tool in tools) tool.name: tool},
        _now = now ?? DateTime.now,
        _toolTimeout = toolTimeout,
        _formatter = formatter ?? ReceiptFormatter(now: now);

  final PendingActionRepository _actions;
  final ChatRepository _messages;
  final Map<String, AssistantTool> _toolsByName;
  final DateTime Function() _now;
  final Duration _toolTimeout;
  final ReceiptFormatter _formatter;

  Future<Map<String, Object?>> confirm(String id) async =>
      (await confirmResponse(id)).toJson();

  Future<ActionResponse> confirmResponse(String id) async {
    final action = await _actions.findById(id);
    if (action == null) throw const ApiFailure(404, 'Action not found.');
    final now = _now().toUtc();

    if (action.status == PendingActionStatus.confirmed) {
      return _payload(action, await _messages.findMessage('action-$id'));
    }
    if (action.status == PendingActionStatus.cancelled ||
        action.status == PendingActionStatus.failed) {
      throw ApiFailure(409, 'Action is ${action.status.name}.');
    }
    if (action.status == PendingActionStatus.expired ||
        now.isAfter(action.expiresAt)) {
      if (action.status == PendingActionStatus.pending) {
        await _actions.resolve(
          action.id,
          PendingActionStatus.expired,
          null,
          now,
        );
      }
      throw const ApiFailure(410, 'Action expired.');
    }
    if (action.status != PendingActionStatus.pending) {
      throw const ApiFailure(409, 'Action cannot be confirmed.');
    }

    final tool = _toolsByName[action.tool];
    if (tool is! OperationTool ||
        tool.effectOf(action.arguments) != ToolEffect.destructive) {
      throw const ApiFailure(409, 'Action cannot be executed.');
    }

    String result;
    String? error;
    try {
      result = await tool.call(action.arguments).timeout(_toolTimeout);
      final decoded = jsonDecode(result);
      if (decoded is Map && decoded['error'] is String) {
        error = (decoded['error'] as String).trim();
      }
    } on TimeoutException {
      error = 'Tool ${action.tool} timed out.';
      result = jsonEncode({'error': error});
    } on Object catch (caught) {
      error = caught.toString();
      if (error.length > 300) error = error.substring(0, 300);
      result = jsonEncode({'error': error});
    }

    final resolved = action.copyWith(
      status: error == null
          ? PendingActionStatus.confirmed
          : PendingActionStatus.failed,
      resultJson: result,
      resolvedAt: now,
    );
    await _actions.resolve(
      resolved.id,
      resolved.status,
      resolved.resultJson,
      now,
    );
    final text = error == null
        ? _formatter.formatToolResult(action.tool, action.arguments, result)
        : _formatter.formatError(action.tool, action.arguments, error);
    final message = ChatMessage(
      id: 'action-${action.id}',
      role: MessageRole.bot,
      text: text,
      createdAt: now,
    );
    await _messages.insertMessage(message);
    return _payload(resolved, message);
  }

  Future<Map<String, Object?>> cancel(String id) async =>
      (await cancelResponse(id)).toJson();

  Future<ActionResponse> cancelResponse(String id) async {
    final action = await _actions.findById(id);
    if (action == null) throw const ApiFailure(404, 'Action not found.');
    final now = _now().toUtc();
    if (action.status == PendingActionStatus.cancelled) {
      final existing = await _messages.findMessage('action-$id');
      return _payload(action, existing);
    }
    if (action.status == PendingActionStatus.confirmed ||
        action.status == PendingActionStatus.failed) {
      throw ApiFailure(409, 'Action is ${action.status.name}.');
    }
    if (action.status == PendingActionStatus.expired ||
        now.isAfter(action.expiresAt)) {
      if (action.status == PendingActionStatus.pending) {
        await _actions.resolve(
          action.id,
          PendingActionStatus.expired,
          null,
          now,
        );
      }
      throw const ApiFailure(410, 'Action expired.');
    }
    if (action.status != PendingActionStatus.pending) {
      throw const ApiFailure(409, 'Action cannot be cancelled.');
    }
    final resolved = action.copyWith(
      status: PendingActionStatus.cancelled,
      resolvedAt: now,
    );
    await _actions.resolve(
      resolved.id,
      resolved.status,
      null,
      now,
    );
    final message = ChatMessage(
      id: 'action-${action.id}',
      role: MessageRole.bot,
      text: 'Cancelled.',
      createdAt: now,
    );
    await _messages.insertMessage(message);
    return _payload(resolved, message);
  }

  Future<ActionResponse> _payload(
    PendingAction action,
    ChatMessage? message,
  ) async => ActionResponse(
        action: action,
        message: message,
        totalMessages: await _messages.count(),
      );
}
