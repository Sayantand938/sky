part of 'open_code_go_reply_engine.dart';

extension _EngineStreaming on _EngineTransport {
  Future<Map<String, Object?>> modelCall(
    Map<String, Object?> payload, {
    String? apiKey,
    void Function(String)? onText,
  }) =>
      withKeyGeneric<Map<String, Object?>>(apiKey, (key) {
        var streamed = false;
        final wrappedOnText = onText == null
            ? null
            : (String text) {
                streamed = true;
                onText(text);
              };
        return withRetry(
          () => guard(() async {
            if (wrappedOnText == null) {
              final response = await open(
                'POST',
                '/chat/completions',
                payload: payload,
                key: key,
                timeout: AppConfig.requestTimeout,
              );
              final body = await readResponse(response);
              return assistantMessage(body);
            }
            return _streamModelCall(
              payload,
              key,
              wrappedOnText,
              allowFallback: true,
            );
          }),
          hasStreamed: () => streamed,
        );
      });

  Future<Map<String, Object?>> _streamModelCall(
    Map<String, Object?> payload,
    String key,
    void Function(String) onText, {
    required bool allowFallback,
  }) async {
    final watch = Stopwatch()..start();
    final response = await open(
      'POST',
      '/chat/completions',
      payload: payload,
      key: key,
      timeout: AppConfig.requestTimeout,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = await response.transform(utf8.decoder).join();
      if (allowFallback &&
          payload.containsKey('stream_options') &&
          response.statusCode >= 400 &&
          response.statusCode < 500 &&
          body.contains('stream_options')) {
        final retryPayload = Map<String, Object?>.of(payload)
          ..remove('stream_options');
        return _streamModelCall(
          retryPayload,
          key,
          onText,
          allowFallback: false,
        );
      }
      throwForStatus(
        response.statusCode,
        body,
        retryAfter: parseRetryAfter(response.headers),
      );
    }
    final content = StringBuffer();
    final reasoning = StringBuffer();
    final toolCalls = <int, _StreamToolCall>{};
    Map<String, Object?>? usage;
    int? firstTokenMs;
    String? finishReason;
    final dataLines = <String>[];

    void dispatch() {
      if (dataLines.isEmpty) return;
      final data = dataLines.join('\n').trim();
      dataLines.clear();
      if (data.isEmpty || data == '[DONE]') return;
      Map<String, Object?>? decoded;
      try {
        final value = jsonDecode(data);
        if (value is Map) {
          decoded = {
            for (final entry in value.entries)
              entry.key.toString(): entry.value,
          };
        }
      } on FormatException {
        decoded = null;
      }
      if (decoded == null) return;
      final rawUsage = decoded['usage'];
      if (rawUsage is Map) usage = usageMap(rawUsage);
      final choices = decoded['choices'];
      if (choices is! List || choices.isEmpty) return;
      final first = choices.first;
      if (first is! Map) return;
      final rawFinish = first['finish_reason'];
      if (rawFinish is String && rawFinish.isNotEmpty) {
        finishReason = rawFinish;
      }
      final delta = first['delta'];
      if (delta is! Map) return;
      final rawReasoning = delta['reasoning_content'] ?? delta['reasoning'];
      if (rawReasoning is String && rawReasoning.isNotEmpty) {
        reasoning.write(rawReasoning);
      }
      final text = delta['content'];
      if (text is String && text.isNotEmpty) {
        firstTokenMs ??= watch.elapsedMilliseconds;
        content.write(text);
        onText(text);
      }
      final rawCalls = delta['tool_calls'];
      if (rawCalls is List) {
        for (var position = 0; position < rawCalls.length; position++) {
          final raw = rawCalls[position];
          if (raw is! Map) continue;
          final index = raw['index'] is int ? raw['index'] as int : position;
          final entry = toolCalls.putIfAbsent(index, () => _StreamToolCall());
          final id = raw['id'];
          if (id is String && id.isNotEmpty) entry.id = id;
          final function = raw['function'];
          if (function is Map) {
            final name = function['name'];
            if (name is String && name.isNotEmpty) entry.name = name;
            final arguments = function['arguments'];
            if (arguments is String) entry.arguments.write(arguments);
          }
        }
      }
    }

    final lines = response
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (line.trim().isEmpty) {
        dispatch();
      } else if (line.startsWith('data:')) {
        var value = line.substring(5);
        if (value.startsWith(' ')) value = value.substring(1);
        dataLines.add(value);
      }
    }
    dispatch();
    final indexed = toolCalls.keys.toList()..sort();
    final result = <String, Object?>{
      'role': 'assistant',
      'content': content.toString(),
      if (reasoning.isNotEmpty) 'reasoning_content': reasoning.toString(),
      if (finishReason != null) '_finish_reason': finishReason,
      if (indexed.isNotEmpty)
        'tool_calls': [
          for (final index in indexed)
            {
              'id': toolCalls[index]!.id.isEmpty
                  ? 'call_$index'
                  : toolCalls[index]!.id,
              'type': 'function',
              'function': {
                'name': toolCalls[index]!.name,
                'arguments': toolCalls[index]!.arguments.toString(),
              },
            },
        ],
    };
    final usageValue = usage;
    if (usageValue != null) {
      if (firstTokenMs != null) {
        usageValue['first_token_ms'] = firstTokenMs;
      }
      result['_usage'] = usageValue;
    } else if (firstTokenMs != null) {
      result['_usage'] = {'first_token_ms': firstTokenMs};
    }
    return result;
  }
}

class _StreamToolCall {
  String id = '';
  String name = '';
  final StringBuffer arguments = StringBuffer();
}
