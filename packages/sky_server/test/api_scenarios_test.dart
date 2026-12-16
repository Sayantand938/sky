import 'dart:convert';

import 'package:sky_core/sky_core.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:shelf/shelf.dart';

// The core's scenario suite, run over HTTP. Same assertions as the facade run.
import '../../sky_core/test/scenarios/sky_scenarios.dart';

/// The HTTP driver: what the web app calls. Maps `{error, field}` + status
/// back to [ApiFailure], so error mapping is part of what the scenarios check.
class HttpDriver implements SkyDriver {
  HttpDriver(this._inner, this._handler);

  final ScenarioFacadeDriver _inner;
  final Handler _handler;

  @override
  int get replyCalls => _inner.replyCalls;

  Future<Map<String, Object?>> _send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final response = await _handler(Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {if (body != null) 'content-type': 'application/json'},
      body: body == null ? null : jsonEncode(body),
    ));
    final text = await response.readAsString();
    final json =
        text.isEmpty ? <String, Object?>{} : jsonDecode(text) as Map<String, Object?>;
    if (response.statusCode >= 400) {
      throw ApiFailure(
        response.statusCode,
        json['error'] as String,
        json['field'] as String?,
      );
    }
    return json;
  }

  @override
  Future<Map<String, Object?>> listChat() => _send('GET', '/api/messages');

  @override
  Future<Map<String, Object?>> send({
    required String id,
    required String text,
  }) =>
      _send('POST', '/api/messages', {'id': id, 'text': text});

  @override
  Future<Map<String, Object?>> clearChat() => _send('DELETE', '/api/messages');

  @override
  Future<Map<String, Object?>> loadSettings() => _send('GET', '/api/settings');

  @override
  Future<Map<String, Object?>> patchSettings({String? theme}) => _send(
        'PATCH',
        '/api/settings',
        {if (theme != null) 'theme': theme},
      );

  @override
  Future<void> close() => _inner.close();
}

void main() => skyScenarios(() async {
      final inner = await openScenarioFacade();
      return HttpDriver(
        inner,
        createHandler(AppServices(backend: inner.backend)),
      );
    });
