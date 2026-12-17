part of 'agent_runner.dart';

String _continuationJoiner(String prefix, String next) {
  if (prefix.isEmpty || next.isEmpty) return '';
  if (prefix.endsWith(' ') ||
      prefix.endsWith('\n') ||
      next.startsWith(' ') ||
      next.startsWith('\n')) {
    return '';
  }
  const noSpaceBefore = ['.', ',', '!', '?', ';', ':', ')', ']', '}'];
  if (noSpaceBefore.any(next.startsWith)) return '';
  return ' ';
}

String _joinContinuation(String prefix, String next) {
  if (prefix.isEmpty) return next;
  if (next.isEmpty) return prefix;
  return '$prefix${_continuationJoiner(prefix, next)}$next';
}

void _addLoopMessage(
  List<Map<String, Object?>> conversation,
  String content,
) {
  if (conversation.isNotEmpty) {
    final last = conversation.last;
    if (last['role'] == 'user' && last['content'] == content) return;
  }
  conversation.add({'role': 'user', 'content': content});
}

Future<AgentRunResult> _runAgentLoop(
  AgentRunner runner, {
  required String systemPrompt,
  required List<Map<String, Object?>> history,
  required AgentModelCall callModel,
  List<Map<String, Object?>> trailing = const [],
  ReplySink? sink,
}) async {
final totalWatch = Stopwatch()..start();
  final conversation = <Map<String, Object?>>[
    {'role': 'system', 'content': systemPrompt},
    for (final message in history)
      {'role': message['role'], 'content': message['content']},
    for (final message in trailing)
      {'role': message['role'], 'content': message['content']},
  ];
  final toolsByName = {for (final tool in runner._tools) tool.name: tool};
  final callStats = <AgentCallStats>[];
  final parkedActions = <ParkedAction>[];
  final parkedByKey = <String, ParkedAction>{};
  final toolCounts = <String, int>{};
  var toolCallsUsed = 0;
  var budgetExhausted = false;
  var toolResultCharsUsed = 0;
  var budgetNudged = false;
  String fallbackAnswer() {
    if (parkedActions.isEmpty) {
      return 'I reached the tool limit before I could finish a final answer. '
          'Please try a narrower question or try again.';
    }
    return [
      'I reached the tool limit before I could finish a final answer. '
          'Here is what was prepared:',
      for (final action in parkedActions)
        if (action.summary.trim().isNotEmpty) action.summary.trim(),
    ].join('\n\n');
  }

  try {
  for (var round = 0; ; round++) {
    final budgetForced = runner._tools.isNotEmpty &&
        (round >= runner.maxToolRounds || toolCallsUsed >= runner.maxToolCalls);
    final allowTools = runner._tools.isNotEmpty && !budgetForced;
    budgetExhausted = budgetForced;
    if (budgetForced && !budgetNudged) {
      budgetNudged = true;
      _addLoopMessage(
        conversation,
        'Tool budget is exhausted. Do not call tools or emit tool-call '
        'markup; answer the user now using the information already gathered.',
      );
    }
    var contentForMessage = '';
    var reasoningForMessage = '';
    var calls = <_ToolCall>[];
    var malformedAttempts = 0;
    var emptyAttempts = 0;
    var lengthRetries = 0;
    var carriedContent = '';
    var attempt = 0;

    sink?.onStatus?.call('thinking', round);
    while (true) {
      final callWatch = Stopwatch()..start();
      var firstTokenMs = -1;
      var accumulated = '';
      var emittedLength = 0;
      var resetSent = false;
      var joinerChecked = false;
      final priorContent = carriedContent;
      void Function(String)? onText;
      if (sink != null && sink.onDelta != null) {
        onText = (chunk) {
          if (firstTokenMs < 0) firstTokenMs = callWatch.elapsedMilliseconds;
          var addition = chunk;
          if (!joinerChecked && priorContent.isNotEmpty) {
            joinerChecked = true;
            final joiner = _continuationJoiner(priorContent, chunk);
            if (joiner.isNotEmpty) addition = '$joiner$chunk';
          }
          accumulated += addition;
          if (accumulated.contains(_dsmlMarker)) {
            if (!resetSent) {
              resetSent = true;
              sink.onReset?.call();
            }
            return;
          }
          final hold = _dsmlHoldback.length;
          final safe = accumulated.length - hold;
          if (safe > emittedLength) {
            sink.onDelta?.call(accumulated.substring(emittedLength, safe));
            emittedLength = safe;
          }
        };
      }
      Map<String, Object?> assistant;
      try {
        assistant = Map<String, Object?>.of(
          await callModel(
            List.unmodifiable(conversation),
            allowTools: allowTools,
            onText: onText,
          ),
        );
      } on Object {
        callWatch.stop();
        callStats.add(AgentCallStats(
          round: round,
          attempt: attempt,
          allowTools: allowTools,
          toolCalls: 0,
          elapsedMs: callWatch.elapsedMilliseconds,
        ));
        rethrow;
      }
      callWatch.stop();
      final usage = _parseAgentUsage(assistant.remove('_usage'));
      final rawFinishReason = assistant.remove('_finish_reason');
      final finishReason =
          rawFinishReason is String ? rawFinishReason : null;
      final rawContent = assistant['content'];
      final content = rawContent is String ? rawContent.trim() : '';
      final rawReasoning = assistant['reasoning_content'];
      reasoningForMessage = rawReasoning is String ? rawReasoning : '';
      contentForMessage = content;
      calls = allowTools
          ? runner._sanitizeToolCalls(assistant['tool_calls'])
          : <_ToolCall>[];
      if (allowTools && calls.isEmpty) {
        final legacy = assistant['function_call'];
        if (legacy is Map) {
          final name = legacy['name'];
          if (name is String && name.isNotEmpty) {
            final rawArgs = legacy['arguments'];
            calls = [
              _ToolCall(
                id: 'function_call_0',
                name: name,
                arguments: rawArgs is String
                    ? rawArgs
                    : rawArgs == null
                        ? '{}'
                        : jsonEncode(rawArgs),
              ),
            ];
          }
        }
      }
      final allowedFinish = finishReason == null ||
          finishReason == 'stop' ||
          finishReason == 'tool_calls' ||
          finishReason == 'function_call' ||
          finishReason == 'length';
      final unknownFinish = !allowedFinish && finishReason != 'content_filter';
      if (unknownFinish && (content.isNotEmpty || calls.isNotEmpty)) {
        runner._onWarning?.call('finish_reason=$finishReason');
      }
      if (finishReason == 'content_filter' ||
          (unknownFinish && content.isEmpty && calls.isEmpty)) {
        callStats.add(AgentCallStats(
          round: round,
          attempt: attempt,
          allowTools: allowTools,
          toolCalls: 0,
          elapsedMs: callWatch.elapsedMilliseconds,
          promptTokens: usage.promptTokens,
          completionTokens: usage.completionTokens,
          cachedPromptTokens: usage.cachedPromptTokens,
          reasoningTokens: usage.reasoningTokens,
          firstTokenMs: firstTokenMs >= 0 ? firstTokenMs : usage.firstTokenMs,
        ));
        if (onText != null && !resetSent) sink!.onReset?.call();
        throw ReplyException(
          finishReason == 'content_filter'
              ? 'Sky reply was blocked by the content filter.'
              : 'Sky stopped unexpectedly ($finishReason).',
        );
      }
      if (finishReason == 'length') {
        callStats.add(AgentCallStats(
          round: round,
          attempt: attempt,
          allowTools: allowTools,
          toolCalls: 0,
          elapsedMs: callWatch.elapsedMilliseconds,
          promptTokens: usage.promptTokens,
          completionTokens: usage.completionTokens,
          cachedPromptTokens: usage.cachedPromptTokens,
          reasoningTokens: usage.reasoningTokens,
          firstTokenMs: firstTokenMs >= 0 ? firstTokenMs : usage.firstTokenMs,
        ));
        if (onText != null && !content.contains(_dsmlMarker)) {
          if (accumulated.length > emittedLength) {
            sink!.onDelta?.call(accumulated.substring(emittedLength));
            emittedLength = accumulated.length;
          }
        }
        if (lengthRetries >= 2) {
          final partial = _joinContinuation(carriedContent, content);
          if (partial.trim().isNotEmpty) {
            return AgentRunResult(
              text: partial,
              calls: List.unmodifiable(callStats),
              toolCallsUsed: toolCallsUsed,
              budgetExhausted: budgetExhausted,
              totalMs: totalWatch.elapsedMilliseconds,
              actions: List.unmodifiable(parkedActions),
              toolCounts: Map.unmodifiable(toolCounts),
            );
          }
          throw const ReplyException(
            'Sky hit the output limit before it could finish.',
          );
        }
        carriedContent = _joinContinuation(carriedContent, content);
        if (content.isNotEmpty) {
          conversation.add({
            'role': 'assistant',
            'content': content,
            if (reasoningForMessage.isNotEmpty)
              'reasoning_content': reasoningForMessage,
          });
        }
        _addLoopMessage(
          conversation,
          'Continue the answer from where it stopped and keep the remaining '
          'text concise.',
        );
        lengthRetries++;
        attempt++;
        continue;
      }
      final hasDsml = calls.isEmpty && content.contains(_dsmlMarker);
      if (hasDsml) {
        final parsed = _parseDsmlToolCalls(content, round);
        if (allowTools && parsed.calls.isNotEmpty) {
          calls = parsed.calls;
          contentForMessage = parsed.remainingText.trim();
        } else if (!allowTools) {
          contentForMessage = parsed.remainingText.trim();
        }
      }
      final unreadableDsml = hasDsml && calls.isEmpty && allowTools;
      final emptyToolReply = allowTools &&
          !hasDsml &&
          calls.isEmpty &&
          contentForMessage.isEmpty;
      final emptyForcedFinal = budgetForced && contentForMessage.isEmpty;
      final stats = AgentCallStats(
        round: round,
        attempt: attempt,
        allowTools: allowTools,
        toolCalls: calls.length,
        elapsedMs: callWatch.elapsedMilliseconds,
        promptTokens: usage.promptTokens,
        completionTokens: usage.completionTokens,
        cachedPromptTokens: usage.cachedPromptTokens,
        reasoningTokens: usage.reasoningTokens,
        firstTokenMs: firstTokenMs >= 0 ? firstTokenMs : usage.firstTokenMs,
      );
      if (emptyToolReply) {
        callStats.add(stats);
        if (emptyAttempts < 1) {
          emptyAttempts++;
          attempt++;
          _addLoopMessage(
            conversation,
            'Reply with a tool call or a plain-text answer.',
          );
          continue;
        }
        throw const ReplyException('Sky returned an empty reply.');
      }
      if (unreadableDsml || emptyForcedFinal) {
        callStats.add(stats);
        if (malformedAttempts < runner.maxMalformedRetries) {
          malformedAttempts++;
          attempt++;
          _addLoopMessage(
            conversation,
            unreadableDsml
                ? 'Respond with a valid tool call using the provided schemas, '
                    'or a plain-text final answer.'
                : 'Tools are disabled for this final answer. Respond in plain '
                    'text using the information already gathered; do not emit '
                    'tool calls or tool-call markup.',
          );
          continue;
        }
        if (unreadableDsml) {
          if (onText != null && !resetSent) sink!.onReset?.call();
          throw const ReplyException('Sky returned an unreadable tool call.');
        }
        final fallback = fallbackAnswer();
        if (onText != null) {
          if (!resetSent) sink!.onReset?.call();
          sink!.onDelta?.call(fallback);
        }
        return AgentRunResult(
          text: fallback,
          calls: List.unmodifiable(callStats),
          toolCallsUsed: toolCallsUsed,
          budgetExhausted: budgetExhausted,
          totalMs: totalWatch.elapsedMilliseconds,
          actions: List.unmodifiable(parkedActions),
          toolCounts: Map.unmodifiable(toolCounts),
        );
      }

      if (onText != null) {
        if (calls.isNotEmpty) {
          if (!resetSent) sink!.onReset?.call();
        } else if (!content.contains(_dsmlMarker)) {
          if (accumulated.length > emittedLength) {
            sink!.onDelta?.call(accumulated.substring(emittedLength));
            emittedLength = accumulated.length;
          }
        } else if (contentForMessage.isNotEmpty) {
          if (!resetSent) sink!.onReset?.call();
          sink!.onDelta?.call(contentForMessage);
        }
      }
      callStats.add(stats);
      break;
    }

    if (calls.isEmpty) {
      final answerText = _joinContinuation(carriedContent, contentForMessage);
      if (answerText.isNotEmpty) {
        return AgentRunResult(
          text: answerText,
          calls: List.unmodifiable(callStats),
          toolCallsUsed: toolCallsUsed,
          budgetExhausted: budgetExhausted,
          totalMs: totalWatch.elapsedMilliseconds,
          actions: List.unmodifiable(parkedActions),
          toolCounts: Map.unmodifiable(toolCounts),
        );
      }
      throw const ReplyException('Sky returned an empty reply.');
    }

    conversation.add({
      'role': 'assistant',
      'content': contentForMessage,
      if (reasoningForMessage.isNotEmpty)
        'reasoning_content': reasoningForMessage,
      'tool_calls': [for (final call in calls) call.toJson()],
    });

    final prepared = <_PreparedCall>[];
    for (final call in calls) {
      toolCounts[call.name] = (toolCounts[call.name] ?? 0) + 1;
      final tool = toolsByName[call.name];
      final parsed = runner._parseArguments(call.arguments);
      var effect = ToolEffect.read;
      if (tool is OperationTool && parsed.arguments != null) {
        effect = tool.effectOf(parsed.arguments!);
      }
      prepared.add(_PreparedCall(
        call: call,
        tool: tool,
        arguments: parsed.arguments,
        parseError: parsed.error,
        effect: effect,
      ));
    }

    sink?.onStatus?.call('tools', round);
    final results = List<String?>.filled(prepared.length, null);
    final parkedThisRound = <int, ParkedAction>{};
    var hasRead = false;
    var index = 0;
    while (index < prepared.length) {
      final item = prepared[index];
      if (item.effect == ToolEffect.read) {
        hasRead = true;
        final segment = <_PreparedCall>[];
        while (index < prepared.length &&
            prepared[index].effect == ToolEffect.read) {
          segment.add(prepared[index]);
          index++;
        }
        final futures = <Future<String>>[];
        final base = index - segment.length;
        for (final entry in segment) {
          if (entry.parseError != null) {
            futures.add(Future.value(entry.parseError!));
          } else if (entry.tool == null) {
            futures.add(Future.value(jsonEncode({
              'error': 'Unknown tool: ${entry.call.name}',
            })));
          } else if (toolCallsUsed >= runner.maxToolCalls) {
            futures.add(Future.value(runner._limitError()));
          } else {
            toolCallsUsed++;
            futures.add(runner._executePrepared(entry));
          }
        }
        final segmentResults = await Future.wait(futures);
        for (var offset = 0; offset < segment.length; offset++) {
          results[base + offset] = segmentResults[offset];
        }
      } else if (item.effect == ToolEffect.write) {
        if (item.parseError != null) {
          results[index] = item.parseError;
        } else if (item.tool == null) {
          results[index] = jsonEncode({
            'error': 'Unknown tool: ${item.call.name}',
          });
        } else if (toolCallsUsed >= runner.maxToolCalls) {
          results[index] = runner._limitError();
        } else {
          toolCallsUsed++;
          results[index] = await runner._executePrepared(item);
        }
        index++;
      } else {
        if (toolCallsUsed >= runner.maxToolCalls) {
          results[index] = runner._limitError();
        } else {
          toolCallsUsed++;
          final parker = runner._actionParker;
          if (parker == null) {
            results[index] = jsonEncode({
              'error':
                  'Destructive operations need user confirmation and are unavailable here.',
            });
          } else {
            final args = item.arguments ?? const <String, Object?>{};
            final key =
                '${item.call.name}:${runner._canonicalArgumentsJson(args)}';
            final existing = parkedByKey[key];
            if (existing != null) {
              parkedThisRound[index] = existing;
              results[index] = jsonEncode({
                'status': 'pending_confirmation',
                'actionId': existing.id,
                'summary': existing.summary,
              });
            } else {
              try {
                final parked = await parker.park(item.call.name, args);
                parkedByKey[key] = parked;
                parkedActions.add(parked);
                parkedThisRound[index] = parked;
                results[index] = jsonEncode({
                  'status': 'pending_confirmation',
                  'actionId': parked.id,
                  'summary': parked.summary,
                });
              } on Object catch (error) {
                results[index] = jsonEncode({
                  'error': 'Could not prepare action: $error',
                });
              }
            }
          }
        }
        index++;
      }
    }

    for (var i = 0; i < calls.length; i++) {
      final raw = results[i] ?? jsonEncode({'error': 'No result.'});
      final remainingTotalChars =
          runner.maxTotalToolResultChars - toolResultCharsUsed;
      final limit = remainingTotalChars < runner.maxToolResultChars
          ? remainingTotalChars
          : runner.maxToolResultChars;
      final content = remainingTotalChars <= 0
          ? jsonEncode({
              'error':
                  'Tool result context budget reached. Answer with what you already know.',
            })
          : runner._truncate(raw, limit);
      toolResultCharsUsed += content.length;
      conversation.add({
        'role': 'tool',
        'tool_call_id': calls[i].id,
        'content': content,
      });
    }

    if (!hasRead && contentForMessage.isEmpty) {
      final lines = <String>[];
      for (var i = 0; i < prepared.length; i++) {
        final item = prepared[i];
        if (item.effect == ToolEffect.write) {
          final args = item.arguments ?? const <String, Object?>{};
          final result = results[i] ?? jsonEncode({'error': 'No result.'});
          lines.add(runner._receiptFormatter.formatToolResult(
            item.call.name,
            args,
            result,
          ));
        } else if (item.effect == ToolEffect.destructive) {
          final parked = parkedThisRound[i];
          if (parked != null) {
            lines.add(parked.summary);
          } else {
            final args = item.arguments ?? const <String, Object?>{};
            final result = results[i] ?? jsonEncode({'error': 'No result.'});
            lines.add(runner._receiptFormatter.formatToolResult(
              item.call.name,
              args,
              result,
            ));
          }
        }
      }
      return AgentRunResult(
        // Blank line between receipts: Markdown folds single newlines.
        text: lines.join('\n\n'),
        calls: List.unmodifiable(callStats),
        toolCallsUsed: toolCallsUsed,
        budgetExhausted: budgetExhausted,
        totalMs: totalWatch.elapsedMilliseconds,
        actions: List.unmodifiable(parkedActions),
        toolCounts: Map.unmodifiable(toolCounts),
      );
    }
  }
  } on Object catch (error) {
    runner._onRunFailed?.call(
      AgentRunResult(
        text: '',
        calls: List.unmodifiable(callStats),
        toolCallsUsed: toolCallsUsed,
        budgetExhausted: budgetExhausted,
        totalMs: totalWatch.elapsedMilliseconds,
        actions: List.unmodifiable(parkedActions),
        toolCounts: Map.unmodifiable(toolCounts),
      ),
      error,
    );
    rethrow;
  }
}
