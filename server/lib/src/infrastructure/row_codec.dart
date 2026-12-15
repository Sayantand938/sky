import 'dart:convert';

String encodeTags(List<String> tags) => jsonEncode(tags);

List<String> decodeTags(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) {
      return decoded.whereType<String>().toList();
    }
  } on FormatException {
    // Malformed stored values fall back to an empty tag list.
  }
  return const [];
}

String? formatNullableTimestamp(DateTime? value) =>
    value?.toUtc().toIso8601String();
