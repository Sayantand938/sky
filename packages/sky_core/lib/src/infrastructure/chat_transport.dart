// Chat-completions transport + response parsing helpers.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../application/contract.dart';

const Duration _timeout = Duration(seconds: 30);

/// One HTTP round trip with transport/HTTP error mapping to
/// [ChatFailure] subtypes. Pure transport — no store or prompt
/// knowledge.
class ChatTransport {
  ChatTransport({
    required this.client,
    required this.apiKey,
    required this.model,
    required this.endpoint,
  });

  final http.Client client;
  final String apiKey;
  final String model;
  final String endpoint;

  /// One chat-completions round trip. Maps transport/HTTP errors to
  /// [ChatFailure] subtypes; returns the first choice's message.
  Future<Map<String, dynamic>> request(
    List<Map<String, Object?>> messages, {
    List<Map<String, Object?>> tools = const [],
    int? maxTokens,
  }) async {
    final http.Response response;
    try {
      response = await client
          .post(
            Uri.parse(endpoint),
            headers: {
              'Authorization': 'Bearer $apiKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': model,
              'messages': messages,
              if (maxTokens != null) 'max_tokens': maxTokens,
              'tools': tools,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const ChatNetworkFailure('Request timed out');
    } on SocketException catch (e) {
      throw ChatNetworkFailure('Network error: ${e.message}');
    } on http.ClientException catch (e) {
      throw ChatNetworkFailure('Network error: ${e.message}');
    }

    switch (response.statusCode) {
      case 200:
        break;
      case 401 || 403:
        throw const ChatAuthFailure();
      case 429:
        throw const ChatRateLimitFailure();
      default:
        throw ChatServerFailure(
          'Mistral API error (HTTP ${response.statusCode})',
        );
    }
    return parseMessage(response.body);
  }
}

Map<String, dynamic> parseMessage(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    throw const ChatServerFailure('Malformed API response');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ChatServerFailure('Malformed API response');
  }
  final choices = decoded['choices'];
  if (choices is! List || choices.isEmpty) {
    throw const ChatServerFailure('Malformed API response');
  }
  final first = choices.first;
  if (first is! Map<String, dynamic>) {
    throw const ChatServerFailure('Malformed API response');
  }
  final message = first['message'];
  if (message is! Map<String, dynamic>) {
    throw const ChatServerFailure('Malformed API response');
  }
  return message;
}

/// The reply text from a message: plain-string content, or the
/// `text` blocks of a reasoning-model content list (a `thinking`
/// block may precede them).
String extractText(Map<String, dynamic> message) {
  final content = message['content'];
  final String text;
  if (content is String) {
    text = content;
  } else if (content is List) {
    text = content
        .whereType<Map<String, dynamic>>()
        .where((block) => block['type'] == 'text')
        .map((block) => block['text'])
        .whereType<String>()
        .join('\n');
  } else {
    throw const ChatServerFailure('Malformed API response');
  }
  if (text.trim().isEmpty) {
    throw const ChatServerFailure('Empty reply from the API');
  }
  return text.trim();
}

Map<String, dynamic>? parseArgs(Object? raw) {
  if (raw is! String) return null;
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  } on FormatException {
    return null;
  }
}
