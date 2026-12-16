import 'dart:math';

const Object _unset = Object();

class Session {
  const Session({
    required this.id,
    required this.startedAt,
    this.stoppedAt,
    this.description,
    this.category = 'general',
    this.tags = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// Always UTC.
  final DateTime startedAt;

  /// Always UTC when present.
  final DateTime? stoppedAt;
  final String? description;
  final String category;
  final List<String> tags;

  /// Always UTC.
  final DateTime createdAt;

  /// Always UTC.
  final DateTime updatedAt;

  bool get isActive => stoppedAt == null;

  int? get durationSeconds => stoppedAt?.difference(startedAt).inSeconds;

  Map<String, Object?> toJson() => {
        'id': id,
        'startedAt': SessionRules.formatTimestamp(startedAt),
        'stoppedAt': stoppedAt?.toUtc().toIso8601String(),
        'description': description,
        'category': category,
        'tags': List<String>.unmodifiable(tags),
        'createdAt': SessionRules.formatTimestamp(createdAt),
        'updatedAt': SessionRules.formatTimestamp(updatedAt),
        'active': isActive,
        'durationSeconds': durationSeconds,
      };

  Session copyWith({
    String? id,
    DateTime? startedAt,
    Object? stoppedAt = _unset,
    Object? description = _unset,
    String? category,
    List<String>? tags,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      Session(
        id: id ?? this.id,
        startedAt: startedAt ?? this.startedAt,
        stoppedAt: identical(stoppedAt, _unset)
            ? this.stoppedAt
            : (stoppedAt as DateTime?),
        description: identical(description, _unset)
            ? this.description
            : (description as String?),
        category: category ?? this.category,
        tags: tags ?? this.tags,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

class SessionQuery {
  const SessionQuery({
    this.from,
    this.to,
    this.category,
    this.tag,
    this.activeOnly = false,
    this.limit = 50,
  });

  /// Inclusive UTC bound.
  final DateTime? from;

  /// Exclusive UTC bound.
  final DateTime? to;
  final String? category;
  final String? tag;
  final bool activeOnly;
  final int limit;
}

class SessionValidationException implements Exception {
  const SessionValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SessionRules {
  static const String defaultCategory = 'general';
  static const int maxCategoryLength = 40;
  static const int maxDescriptionLength = 2000;
  static const int maxTags = 20;
  static const int maxTagLength = 40;

  static String normalizeCategory(Object? value) {
    if (value == null) return defaultCategory;
    if (value is! String) {
      throw const SessionValidationException('category must be a string');
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return defaultCategory;
    if (trimmed.length > maxCategoryLength) {
      throw const SessionValidationException(
        'category must be at most $maxCategoryLength characters',
      );
    }
    return trimmed;
  }

  static String? normalizeDescription(Object? value) {
    if (value == null) return null;
    if (value is! String) {
      throw const SessionValidationException('description must be a string');
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxDescriptionLength) {
      throw const SessionValidationException(
        'description must be at most $maxDescriptionLength characters',
      );
    }
    return trimmed;
  }

  static List<String> normalizeTags(Object? value) {
    if (value == null) return [];
    if (value is! List) {
      throw const SessionValidationException('tags must be a list');
    }
    final seen = <String>{};
    final result = <String>[];
    for (final entry in value) {
      if (entry is! String) {
        throw const SessionValidationException(
          'each tag must be a string',
        );
      }
      final trimmed = entry.trim();
      if (trimmed.isEmpty) {
        throw const SessionValidationException('tags cannot be empty');
      }
      if (trimmed.length > maxTagLength) {
        throw const SessionValidationException(
          'each tag must be at most $maxTagLength characters',
        );
      }
      if (seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    if (result.length > maxTags) {
      throw const SessionValidationException(
        'at most $maxTags tags are allowed',
      );
    }
    return result;
  }

  static final RegExp _timestampPattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})'
    r'(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?'
    r'(Z|[+-]\d{2}:?\d{2})?)?$',
    caseSensitive: false,
  );

  static DateTime parseTimestamp(Object? value, {required String field}) {
    if (value is DateTime) return value.toUtc();
    if (value is String) {
      final trimmed = value.trim();
      final match =
          trimmed.isEmpty ? null : _timestampPattern.firstMatch(trimmed);
      final parsed = match == null ? null : _parseValidMatch(trimmed, match);
      if (parsed == null) {
        throw SessionValidationException(
          '$field must be a valid ISO-8601 timestamp',
        );
      }
      return parsed.toUtc();
    }
    throw SessionValidationException(
      '$field must be an ISO-8601 timestamp string or DateTime',
    );
  }

  static DateTime? _parseValidMatch(String raw, RegExpMatch match) {
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = match.group(4) == null ? 0 : int.parse(match.group(4)!);
    final minute = match.group(5) == null ? 0 : int.parse(match.group(5)!);
    final second = match.group(6) == null ? 0 : int.parse(match.group(6)!);
    final offset = match.group(8);
    if (month < 1 || month > 12) return null;
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    if (day < 1 || day > daysInMonth) return null;
    if (hour > 23 || minute > 59 || second > 59) return null;
    if (offset != null && offset.toUpperCase() != 'Z') {
      final digits = offset.substring(1).replaceAll(':', '');
      final offsetHour = int.parse(digits.substring(0, 2));
      final offsetMinute = int.parse(digits.substring(2, 4));
      if (offsetHour > 23 || offsetMinute > 59) return null;
    }
    return DateTime.tryParse(raw);
  }

  static String formatTimestamp(DateTime value) =>
      value.toUtc().toIso8601String();

  static String generateId(DateTime now) {
    final micros = now.toUtc().microsecondsSinceEpoch;
    final random = Random.secure();
    final bytes = List<int>.generate(4, (_) => random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'sess_${micros.toRadixString(36)}_$hex';
  }
}
