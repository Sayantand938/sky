part of 'open_code_go_reply_engine.dart';

class _EngineTransport {
  _EngineTransport({
    required String? baseUrl,
    required this.now,
  })  : baseUrl = (baseUrl ?? AppConfig.defaultBaseUrl)
            .replaceFirst(RegExp(r'/+$'), ''),
        _client = HttpClient()
          ..idleTimeout = AppConfig.idleTimeout
          ..connectionTimeout = AppConfig.connectTimeout;

  final String baseUrl;
  final DateTime Function() now;
  final HttpClient _client;
  String? _cachedKey;
  DateTime? _cachedKeyExpiry;

  static const _sessionId = 'sky-local-chat';

  Map<String, Object?> assistantMessage(String body) {
    final decoded = decode(body);
    final choices = decoded?['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map) {
        final message = first['message'];
        if (message is Map) {
          final result = {
            for (final entry in message.entries)
              entry.key.toString(): entry.value,
          };
          final reasoningContent = result['reasoning_content'];
          final reasoning = result['reasoning'];
          if ((reasoningContent is! String || reasoningContent.isEmpty) &&
              reasoning is String &&
              reasoning.isNotEmpty) {
            result['reasoning_content'] = reasoning;
          }
          final usage = decoded?['usage'];
          if (usage is Map) {
            result['_usage'] = usageMap(usage);
          }
          final finish = first['finish_reason'];
          if (finish is String && finish.isNotEmpty) {
            result['_finish_reason'] = finish;
          }
          return result;
        }
      }
    }
    throw const ReplyException('Sky returned an empty reply.');
  }

  Map<String, Object?> usageMap(Map usage) {
    int? intAt(Object? value) => value is int ? value : null;
    final promptDetails = usage['prompt_tokens_details'];
    int? cached;
    if (promptDetails is Map) cached = intAt(promptDetails['cached_tokens']);
    cached ??= intAt(usage['prompt_cache_hit_tokens']);
    final completionDetails = usage['completion_tokens_details'];
    int? reasoning;
    if (completionDetails is Map) {
      reasoning = intAt(completionDetails['reasoning_tokens']);
    }
    return {
      'prompt_tokens': intAt(usage['prompt_tokens']),
      'completion_tokens': intAt(usage['completion_tokens']),
      'cached_prompt_tokens': cached,
      'reasoning_tokens': reasoning,
    };
  }

  Future<ModelCatalog> listModels({String? apiKey}) async {
    final body = await get('/models', apiKey: apiKey);
    final decoded = decode(body);
    final data = decoded?['data'];
    final models = <ModelInfo>[];
    if (data is List) {
      for (final entry in data) {
        if (entry is! Map) continue;
        final id = entry['id'];
        final type = entry['type'];
        if (id is! String || id.isEmpty) continue;
        if (type is String && type != 'chat') continue;
        final name = entry['name'];
        models.add(
          ModelInfo(
            id: id,
            name: name is String && name.trim().isNotEmpty ? name.trim() : id,
          ),
        );
      }
    }
    return ModelCatalog(
      defaultModel: ReplyEngine.defaultModel,
      models: models,
    );
  }

  Future<HttpClientResponse> open(
    String method,
    String path, {
    Map<String, Object?>? payload,
    required String key,
    required Duration timeout,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final request = method == 'POST'
        ? await _client.postUrl(uri)
        : await _client.getUrl(uri);
    _setHeaders(request, key);
    if (payload != null) {
      request.add(utf8.encode(jsonEncode(payload)));
    }
    return request.close().timeout(timeout);
  }

  Future<T> guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ReplyException {
      rethrow;
    } on TimeoutException {
      throw const ReplyException('OpenCode Go timed out. Try again.');
    } on SocketException {
      throw const ReplyException(
        'Could not reach OpenCode Go. Check your connection and try again.',
      );
    } on HttpException {
      throw const ReplyException(
        'Could not reach OpenCode Go. Check your connection and try again.',
      );
    }
  }

  Future<T> withRetry<T>(
    Future<T> Function() action, {
    required bool Function() hasStreamed,
  }) async {
    final watch = Stopwatch()..start();
    for (var attempt = 1;; attempt++) {
      final remaining = AppConfig.modelCallDeadline - watch.elapsed;
      if (remaining <= Duration.zero) {
        throw const ReplyException('OpenCode Go timed out. Try again.');
      }
      try {
        return await action().timeout(remaining);
      } on TimeoutException {
        const error = ReplyException('OpenCode Go timed out. Try again.');
        if (hasStreamed() || attempt >= AppConfig.modelMaxAttempts) {
          throw error;
        }
        final delay = retryDelay(error, attempt);
        if (watch.elapsed + delay >= AppConfig.modelCallDeadline) throw error;
        if (delay > Duration.zero) {
          await Future<void>.delayed(delay);
        }
      } on Object catch (error) {
        if (!isRetryable(error) ||
            hasStreamed() ||
            attempt >= AppConfig.modelMaxAttempts) {
          rethrow;
        }
        final delay = retryDelay(error, attempt);
        if (watch.elapsed + delay >= AppConfig.modelCallDeadline) rethrow;
        if (delay > Duration.zero) {
          await Future<void>.delayed(delay);
        }
      }
    }
  }

  bool isRetryable(Object error) {
    if (error is! ReplyException) return false;
    final code = error.statusCode;
    return code == 408 || code == 429 || code >= 500;
  }

  Duration retryDelay(Object error, int attempt) {
    Duration? requested;
    if (error is _StatusReplyException) requested = error.retryAfter;
    final delay = requested ??
        Duration(
          milliseconds: AppConfig.modelRetryBaseDelay.inMilliseconds *
              (1 << (attempt - 1)),
        );
    if (delay > AppConfig.modelRetryMaxDelay) {
      return AppConfig.modelRetryMaxDelay;
    }
    if (delay.isNegative) return Duration.zero;
    return delay;
  }

  Future<String> get(String path, {String? apiKey}) => withKeyGeneric<String>(
      apiKey,
      (key) => guard(() async {
            final response = await open(
              'GET',
              path,
              key: key,
              timeout: AppConfig.modelsTimeout,
            );
            return readResponse(response);
          }));

  Future<T> withKeyGeneric<T>(
    String? explicitKey,
    Future<T> Function(String key) request,
  ) async {
    final provided = explicitKey?.trim();
    if (provided != null && provided.isNotEmpty) {
      return request(provided);
    }
    var key = await _localKey();
    try {
      return await request(key);
    } on ReplyException catch (error) {
      if (!error.message.contains('rejected')) rethrow;
      _cachedKey = null;
      _cachedKeyExpiry = null;
      key = await _localKey();
      return request(key);
    }
  }

  void _setHeaders(HttpClientRequest request, String key) {
    request.headers
      ..set('authorization', 'Bearer $key')
      ..set('accept', 'application/json')
      ..set('content-type', 'application/json')
      ..set('x-opencode-session', _sessionId);
  }

  Future<String> readResponse(HttpClientResponse response) async {
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    throwForStatus(
      response.statusCode,
      body,
      retryAfter: parseRetryAfter(response.headers),
    );
  }

  Never throwForStatus(
    int statusCode,
    String body, {
    Duration? retryAfter,
  }) {
    if (statusCode == 401 || statusCode == 403) {
      throw ReplyException(
        'OpenCode Go rejected the API key. Check it in Settings.',
        statusCode: statusCode,
      );
    }
    final message = _errorMessage(body);
    throw _StatusReplyException(
      message ?? 'OpenCode Go request failed ($statusCode).',
      statusCode: statusCode,
      retryAfter: retryAfter,
    );
  }

  Duration? parseRetryAfter(HttpHeaders headers) {
    final raw = headers.value('retry-after')?.trim();
    if (raw == null || raw.isEmpty) return null;
    final seconds = int.tryParse(raw);
    if (seconds != null) {
      return seconds < 0 ? Duration.zero : Duration(seconds: seconds);
    }
    try {
      final when = HttpDate.parse(raw);
      final difference = when.difference(now());
      return difference.isNegative ? Duration.zero : difference;
    } on Object {
      return null;
    }
  }

  String? _errorMessage(String body) {
    final decoded = decode(body);
    if (decoded == null) return null;
    final error = decoded['error'];
    if (error is String && error.trim().isNotEmpty) return error.trim();
    if (error is Map) {
      final message = error['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    }
    return null;
  }

  Map<String, Object?>? decode(String body) {
    try {
      final value = jsonDecode(body);
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }

  Future<String> _localKey() async {
    final fromEnv = ServerConfig.apiKeyFromEnvironment(Platform.environment);
    if (fromEnv != null) return fromEnv;
    final cached = _cachedKey;
    final expiry = _cachedKeyExpiry;
    if (cached != null &&
        (expiry == null ||
            expiry.isAfter(now().add(AppConfig.keyExpirySkew)))) {
      return cached;
    }
    try {
      final result = await Process.run('opencode', const ['auth', 'export']);
      if (result.exitCode == 0 && result.stdout is String) {
        final decoded = jsonDecode(result.stdout as String);
        if (decoded is List) {
          for (final entry in decoded) {
            if (entry is! Map) continue;
            if (entry['integrationID'] != 'opencode') continue;
            if (entry['active'] == false) continue;
            final value = entry['value'];
            if (value is! Map) continue;
            final access = value['access'];
            if (access is! String || access.isEmpty) continue;
            _cachedKey = access;
            final expires = value['expires'];
            _cachedKeyExpiry = expires is num
                ? DateTime.fromMillisecondsSinceEpoch(expires.toInt())
                : null;
            return access;
          }
        }
      }
    } on Object {
      // Fall through to the helpful message below.
    }
    throw const ReplyException(
      'Add an OpenCode API key in Settings to chat.',
    );
  }

  Future<void> close() async {
    _client.close(force: true);
  }
}

class _StatusReplyException extends ReplyException {
  const _StatusReplyException(
    super.message, {
    super.statusCode,
    this.retryAfter,
  });

  final Duration? retryAfter;
}
