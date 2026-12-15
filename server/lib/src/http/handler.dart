import 'dart:io';
import 'dart:math';

import 'package:http_parser/http_parser.dart';
import 'package:shelf/shelf.dart';

import '../application/action_service.dart';
import '../application/api_failure.dart';
import '../application/chat_service.dart';
import '../domain/reply_engine.dart';
import '../domain/validate_message.dart';
import 'action_routes.dart';
import 'chat_routes.dart';
import 'json_response.dart';

/// Every service, non-nullable: a forgotten one is a compile error.
class AppServices {
  const AppServices({required this.chat, required this.actions});
  final ChatService chat;
  final ActionService actions;
}

final _random = Random.secure();
final _usableId = RegExp(r'^[\x21-\x7e]{1,128}$');

String _requestId(Request request) {
  final inbound = request.headers['x-request-id'];
  if (inbound != null && _usableId.hasMatch(inbound)) return inbound;
  return [
    for (var i = 0; i < 16; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

bool _isLocalOrigin(String origin) {
  final host = Uri.tryParse(origin)?.host;
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '::1' ||
      (host?.endsWith('.localhost') ?? false);
}

bool _isJson(String? raw) {
  if (raw == null) return false;
  try {
    return MediaType.parse(raw).mimeType == 'application/json';
  } on FormatException {
    return false;
  }
}

Handler createHandler(AppServices services) {
  final groups = <RouteGroup>[
    chatRoutes(services.chat),
    actionRoutes(services.actions),
  ];

  Future<Response> dispatch(Request request) async {
    final origin = request.headers['origin'];
    if (origin != null && !_isLocalOrigin(origin)) {
      return errorResponse(403, 'Forbidden origin.');
    }
    if (const {'POST', 'PUT', 'PATCH'}.contains(request.method) &&
        !_isJson(request.headers['content-type'])) {
      return errorResponse(415, 'Content-Type must be application/json.');
    }
    if (request.method == 'GET') {
      if (request.url.path == 'health') {
        return jsonResponse(200, {'status': 'ok'});
      }
      if (request.url.path == 'api/contract') {
        return jsonResponse(200, {
          'chat': {
            ...MessageLimits.toJson(),
            'defaultModel': ReplyEngine.defaultModel,
            'defaultModelName': ReplyEngine.defaultModelName,
          },
        });
      }
    }
    for (final group in groups) {
      final response = await group(request);
      if (response != null) return response;
    }
    return errorResponse(404, 'Not found.');
  }

  return (request) async {
    final id = _requestId(request);
    final watch = Stopwatch()..start();
    Response response;
    try {
      response = await dispatch(request);
    } on ApiFailure catch (failure) {
      response = jsonResponse(failure.statusCode, failure.toJson());
    } catch (error, stack) {
      stderr.writeln('unhandled error req=$id: $error\n$stack');
      response = errorResponse(500, 'Internal server error.');
    }
    stdout.writeln('${request.method} /${request.url.path} '
        '${response.statusCode} ${watch.elapsedMilliseconds}ms req=$id');
    return response.change(headers: {'X-Request-Id': id});
  };
}
