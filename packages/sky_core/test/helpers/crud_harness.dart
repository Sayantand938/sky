// Shared helpers for the CRUD tool tests: canned API
// responses and the two-round tool client.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'backend_harness.dart';

http.Response textResponse(String text) => http.Response(
      jsonEncode({
        'choices': [
          {
            'message': {'role': 'assistant', 'content': text},
          },
        ],
      }),
      200,
    );

/// A client that makes [tool] on round 1, then replies [reply].
/// Returns the client and a getter for the captured tool-result
/// message sent back to the model on round 2.
(MockClient, List<dynamic> Function()) toolClient(
  String toolName,
  Map<String, Object?> args,
  String reply,
) {
  var round = 0;
  late List<dynamic> captured;
  final client = MockClient((request) async {
    round++;
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    captured = body['messages'] as List<dynamic>;
    if (round == 1) return toolResponse('call1', toolName, args);
    return textResponse(reply);
  });
  return (client, () => captured);
}
