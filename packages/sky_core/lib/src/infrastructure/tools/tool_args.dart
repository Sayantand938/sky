// Shared tool-argument helpers — parsing and validating the
// JSON arguments every tool call carries (ids, dates, ranges).
// Pure functions; used by the per-domain tool executors.

import '../../domain/periods.dart';

/// Tool ids arrive as JSON numbers — accept int or integral double.
int? intId(Object? raw) {
  if (raw is int) return raw;
  if (raw is double && raw == raw.roundToDouble()) return raw.toInt();
  return null;
}

/// A date-time tool argument: the keyword "now" (any case) or an
/// ISO 8601 string. Null when absent or malformed.
DateTime? dateTimeArg(Object? raw) {
  if (raw is! String) return null;
  if (raw.toLowerCase() == 'now') return DateTime.now();
  return DateTime.tryParse(raw);
}

/// A YYYY-MM-DD tool argument. Null when absent or malformed.
DateTime? dateArg(Object? raw) {
  if (raw is! String) return null;
  return Periods.parseDayKey(raw);
}

/// A non-empty trimmed string argument, or null.
String? optString(Object? raw) =>
    raw is String && raw.trim().isNotEmpty ? raw.trim() : null;

/// Validates the date/from/to combination shared by the list
/// tools and writes the parsed values into [out]. Returns an
/// error string when the combination is invalid, else null.
String? parseRangeArgs(Map<String, dynamic> args, ToolRange out) {
  final dateRaw = args['date'];
  final fromRaw = args['from'];
  final toRaw = args['to'];
  if (dateRaw != null && (fromRaw != null || toRaw != null)) {
    return 'Error: use date or from/to, not both';
  }
  if ((fromRaw == null) != (toRaw == null)) {
    return 'Error: from and to must be given together';
  }
  if (dateRaw != null) {
    final date = dateArg(dateRaw);
    if (date == null) return 'Error: date must be YYYY-MM-DD';
    out.date = date;
  }
  if (fromRaw != null) {
    final from = dateArg(fromRaw);
    final to = dateArg(toRaw);
    if (from == null || to == null) {
      return 'Error: from and to must be YYYY-MM-DD';
    }
    out.from = from;
    out.to = to;
  }
  return null;
}

/// The journal day for a tool call: the optional `date` argument
/// (YYYY-MM-DD) or today. Null when the date is malformed.
DateTime? journalDay(Object? raw) {
  if (raw == null) return DateTime.now();
  if (raw is! String) return null;
  return Periods.parseDayKey(raw);
}

/// Parsed date/from/to arguments shared by the list tools.
class ToolRange {
  DateTime? date;
  DateTime? from;
  DateTime? to;
}
