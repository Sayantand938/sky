import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/chat_message.dart';
import '../domain/reply_engine.dart';

class OpenCodeGoReplyEngine implements ReplyEngine {
  OpenCodeGoReplyEngine({String? baseUrl, DateTime Function()? now})
      : _baseUrl = (baseUrl ?? 'https://opencode.ai/inference/go/openai/v1').replaceFirst(
          RegExp(r'/+$'),
          '',
        ),
        _now = now ?? DateTime.now;

  final String _baseUrl;
  final DateTime Function() _now;
  String? _cachedKey;
  DateTime? _cachedKeyExpiry;

  static const _sessionId = 'sky-local-chat';

  @override
  Future<String> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
  }) async {
    final chosenModel = (model == null || model.trim().isEmpty)
        ? ReplyEngine.defaultModel
        : model.trim();
    final history = messages.length > 20
        ? messages.sublist(messages.length - 20)
        : messages;
    final payload = {
      'model': chosenModel,
      'messages': [
        {
          'role': 'system',
          'content':
              'You are Sky, a helpful, concise AI assistant. Use Markdown when it helps (headings, lists, code blocks, tables).',
        },
        for (final message in history)
          {
            'role': message.role == MessageRole.user ? 'user' : 'assistant',
            'content': message.text,
          },
      ],
      'stream': false,
    };

    final body = await _post('/chat/completions', payload, apiKey: apiKey);
    final decoded = _decode(body);
    final choices = decoded?['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map) {
        final message = first['message'];
        if (message is Map) {
          final content = message['content'];
          if (content is String && content.trim().isNotEmpty) {
            return content.trim();
          }
        }
      }
    }
    throw const ReplyException('Sky returned an empty reply.');
  }

  @override
  Future<ModelCatalog> listModels({String? apiKey}) async {
    final body = await _get('/models', apiKey: apiKey);
    final decoded = _decode(body);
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
            name: name is String && name.trim().isNotEmpty
                ? name.trim()
                : id,
          ),
        );
      }
    }
    return ModelCatalog(
      defaultModel: ReplyEngine.defaultModel,
      models: models,
    );
  }

  Future<String> _post(
    String path,
    Map<String, Object?> payload, {
    String? apiKey,
  }) async {
    return _withKey(apiKey, (key) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client.postUrl(Uri.parse('$_baseUrl$path'));
        _setHeaders(request, key);
        request.add(utf8.encode(jsonEncode(payload)));
        final response =
            await request.close().timeout(const Duration(seconds: 120));
        return await _readResponse(response);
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
      } finally {
        client.close(force: true);
      }
    });
  }

  Future<String> _get(String path, {String? apiKey}) async {
    return _withKey(apiKey, (key) async {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client.getUrl(Uri.parse('$_baseUrl$path'));
        _setHeaders(request, key);
        final response =
            await request.close().timeout(const Duration(seconds: 30));
        return await _readResponse(response);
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
      } finally {
        client.close(force: true);
      }
    });
  }

  Future<String> _withKey(
    String? explicitKey,
    Future<String> Function(String key) request,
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

  Future<String> _readResponse(HttpClientResponse response) async {
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const ReplyException(
        'OpenCode Go rejected the API key. Check it in Settings.',
      );
    }
    final message = _errorMessage(body);
    throw ReplyException(
      message ?? 'OpenCode Go request failed (${response.statusCode}).',
    );
  }

  String? _errorMessage(String body) {
    final decoded = _decode(body);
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

  Map<String, Object?>? _decode(String body) {
    try {
      final value = jsonDecode(body);
      return value is Map<String, Object?> ? value : null;
    } on FormatException {
      return null;
    }
  }

  Future<String> _localKey() async {
    final env = Platform.environment;
    final fromEnv =
        env['OPENCODE_API_KEY']?.trim() ?? env['OPENCODE_GO_API_KEY']?.trim();
    if (fromEnv != null && fromEnv.isNotEmpty) return fromEnv;

    final cached = _cachedKey;
    final expiry = _cachedKeyExpiry;
    if (cached != null &&
        (expiry == null ||
            expiry.isAfter(_now().add(const Duration(seconds: 30))))) {
      return cached;
    }

    try {
      final result = await Process.run(
        'opencode',
        const ['auth', 'export'],
      );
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
}
