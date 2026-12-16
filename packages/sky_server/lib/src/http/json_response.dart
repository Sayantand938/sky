import 'dart:convert';

import 'package:shelf/shelf.dart';

const _noStore = {'Cache-Control': 'no-store'};

Response jsonResponse(int status, Object? body) => Response(
      status,
      body: jsonEncode(body),
      headers: {'Content-Type': 'application/json; charset=utf-8', ..._noStore},
    );

Response errorResponse(int status, String message, [String? field]) =>
    jsonResponse(
        status, {'error': message, if (field != null) 'field': field});

Response noContent() => Response(204, headers: _noStore);
