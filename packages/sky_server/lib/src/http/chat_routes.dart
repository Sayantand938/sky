import 'package:sky_core/sky_core.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import 'json_response.dart';
import 'request_body.dart';

/// Returns null when the request is not for this group.
typedef RouteGroup = Future<Response?> Function(Request request);

RouteGroup chatRoutes(SkyBackend backend) => (request) async {
      final path = request.url.pathSegments;
      if (path.length == 3 &&
          path[0] == 'api' &&
          path[1] == 'messages' &&
          path[2] == 'stream') {
        if (request.method != 'POST') return null;
        final body = await readJsonObject(request);
        return _streamResponse(
          backend,
          id: optionalString(body, 'id') ?? '',
          text: optionalString(body, 'text') ?? '',
          apiKey: optionalString(body, 'apiKey'),
        );
      }
      if (path.length != 2 || path[0] != 'api') return null;

      if (path[1] == 'models') {
        if (request.method != 'GET') return null;
        final catalog = await backend.models(
          apiKey: request.headers['x-opencode-api-key'],
        );
        return jsonResponse(200, catalog.toJson());
      }

      if (path[1] != 'messages') return null;

      switch (request.method) {
        case 'GET':
          final page = await backend.loadChat();
          return jsonResponse(200, {
            'messages': [for (final message in page.messages) message.toJson()],
            'totalMessages': page.totalMessages,
          });
        case 'POST':
          final body = await readJsonObject(request);
          final sent = await backend.sendOnce(
            id: optionalString(body, 'id') ?? '',
            text: optionalString(body, 'text') ?? '',
            apiKey: optionalString(body, 'apiKey'),
          );
          return jsonResponse(201, sent.toJson());
        case 'DELETE':
          final page = await backend.clearConversation();
          return jsonResponse(200, {
            'messages': [for (final message in page.messages) message.toJson()],
            'totalMessages': page.totalMessages,
          });
        default:
          return null;
      }
    };

Response _streamResponse(
  SkyBackend backend, {
  required String id,
  required String text,
  String? apiKey,
}) {
  final controller = StreamController<List<int>>();
  var closed = false;

  void write(String event, Object? data) {
    if (closed) return;
    try {
      controller.add(
        utf8.encode('event: $event\ndata: ${jsonEncode(data)}\n\n'),
      );
    } on Object {
      // The client disconnected; keep running so the exchange is still stored.
    }
  }

  Future<void> run() async {
    try {
      await for (final event in backend.sendMessage(
        id: id,
        text: text,
        apiKey: apiKey,
      )) {
        switch (event) {
          case SkyChatStatus(:final phase, :final round):
            write('status', {'phase': phase, 'round': round});
          case SkyChatDelta(:final text):
            write('delta', {'text': text});
          case SkyChatReset():
            write('reset', <String, Object?>{});
          case SkyChatDone(:final sent):
            write('done', sent.toJson());
          case SkyChatError(:final failure):
            write('error', failure.toJson());
        }
      }
    } on Object catch (error, stack) {
      stderr.writeln('stream error: $error\n$stack');
      write('error', {'error': 'Internal server error.'});
    } finally {
      closed = true;
      try {
        await controller.close();
      } on Object {
        // Listener already gone.
      }
    }
  }

  unawaited(run());
  return Response(
    200,
    body: controller.stream,
    headers: {
      'Content-Type': 'text/event-stream; charset=utf-8',
      'Cache-Control': 'no-store',
    },
  );
}
