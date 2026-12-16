import 'package:sky_core/sky_core.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';

import '../config.dart';

const int maxBodyBytes = ServerDefaults.maxBodyBytes;
const _tooLarge = ApiFailure(413, 'Request body is too large.', 'body');
const _badShape =
    ApiFailure(400, 'Request body must be a JSON object.', 'body');

Future<Map<String, Object?>> readJsonObject(Request request) async {
  if ((request.contentLength ?? 0) > maxBodyBytes) throw _tooLarge;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in request.read()) {
    bytes.add(chunk);
    if (bytes.length > maxBodyBytes) throw _tooLarge;
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
  } on FormatException {
    throw _badShape;
  }
  if (decoded is! Map<String, Object?>) throw _badShape;
  return decoded;
}

/// Null when absent; a 400 naming the field when it is not a string.
String? optionalString(Map<String, Object?> body, String field) {
  if (!body.containsKey(field)) return null;
  final value = body[field];
  if (value is String) return value;
  throw ApiFailure(400, '$field must be text.', field);
}
