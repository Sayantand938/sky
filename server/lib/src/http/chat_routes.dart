import 'package:shelf/shelf.dart';

import '../application/chat_service.dart';
import 'json_response.dart';
import 'request_body.dart';

/// Returns null when the request is not for this group.
typedef RouteGroup = Future<Response?> Function(Request request);

RouteGroup chatRoutes(ChatService service) => (request) async {
      final path = request.url.pathSegments;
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
