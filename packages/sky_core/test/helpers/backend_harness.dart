import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:sky_core/sky_core.dart';

/// Shared test key — every backend test uses a fake BYOK key.
const key = 'test-key';

/// Builds a chat message with a fixed timestamp.
ChatMessage msg(int id, MessageAuthor author, String text) => ChatMessage(
  id: id,
  author: author,
  text: text,
  sentAt: DateTime.utc(2026, 1, 1),
);

/// A mock API response whose assistant message makes one tool call.
http.Response toolResponse(
  String id,
  String name,
  Map<String, Object?> args,
) => http.Response(
  jsonEncode({
    'choices': [
      {
        'message': {
          'role': 'assistant',
          'content': null,
          'tool_calls': [
            {
              'id': id,
              'type': 'function',
              'function': {'name': name, 'arguments': jsonEncode(args)},
            },
          ],
        },
      },
    ],
  }),
  200,
);
