import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';

import '../application/api_failure.dart';
import '../application/chat_service.dart';
import '../domain/reply_engine.dart';
import 'json_response.dart';
import 'request_body.dart';

/// Returns null when the request is not for this group.
typedef RouteGroup = Future<Response?> Function(Request request);

RouteGroup chatRoutes(ChatService service) => (request) async {
      final path = request.url.pathSegments;
      if (path.length == 3 &&
          path[0] == 'api' &&
          path[1] == 'messages' &&
          path[2] == 'stream') {
        if (request.method != 'POST') return null;
        final body = await readJsonObject(request);
        return _streamResponse(
          service,
          id: optionalString(body, 'id') ?? '',
          text: optionalString(body, 'text') ?? '',
          apiKey: optionalString(body, 'apiKey'),
        );
      }
      if (path.length != 2 || path[0] != 'api') return null;

      if (path[1] == 'models') {
        if (request.method != 'GET') return null;
        final catalog = await service.models(
          apiKey: request.headers['x-opencode-api-key'],
        );
        return jsonResponse(200, catalog.toJson());
      }

      if (path[1] != 'messages') return null;

      switch (request.method) {
        case 'GET':
          final page = await service.list();
          return jsonResponse(200, {
            'messages': [for (final message in page.messages) message.toJson()],
            'totalMessages': page.totalMessages,
          });
        case 'POST':
          final body = await readJsonObject(request);
          final sent = await service.send(
            id: optionalString(body, 'id') ?? '',
            text: optionalString(body, 'text') ?? '',
            apiKey: optionalString(body, 'apiKey'),
          );
          return jsonResponse(201, sent.toJson());
        case 'DELETE':
          final page = await service.clear();
          return jsonResponse(200, {
            'messages': [for (final message in page.messages) message.toJson()],
            'totalMessages': page.totalMessages,
          });
        default:
          return null;
      }
    };

Response _streamResponse(
  ChatService service, {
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
    final sink = ReplySink(
      onDelta: (delta) => write('delta', {'text': delta}),
      onReset: () => write('reset', <String, Object?>{}),
      onStatus: (phase, round) => write('status', {
        'phase': phase,
        'round': round,
      }),
    );
    try {
      final sent = await service.send(
        id: id,
        text: text,
        apiKey: apiKey,
        sink: sink,
      );
      write('done', sent.toJson());
    } on ApiFailure catch (failure) {
      write('error', failure.toJson());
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
