part of 'transaction.dart';

class FinanceRules {
  static const int maxCategoryLength = 40;
  static const int maxPersonLength = 120;
  static const int maxPlaceLength = 120;
  static const int maxDescriptionLength = 2000;
  static const int maxTags = 20;
  static const int maxTagLength = 40;

  static String formatInr(int paise) {
    final negative = paise < 0;
    final absolute = paise.abs();
    final whole = absolute ~/ 100;
    final fraction = (absolute % 100).toString().padLeft(2, '0');
    return '${negative ? '-' : ''}₹$whole.$fraction';
  }

  static int parseAmountMinor(Object? value) {
    if (value is! int || value <= 0) {
      throw const TransactionValidationException(
        'amountMinor must be a positive integer number of paise '
        '(₹250.50 = 25050).',
      );
    }
    return value;
  }

  static TransactionType parseType(Object? value) {
    if (value is TransactionType) return value;
    if (value is String) {
      switch (value.trim().toLowerCase()) {
        case 'income':
          return TransactionType.income;
        case 'expense':
          return TransactionType.expense;
      }
    }
    throw const TransactionValidationException(
      "type must be 'income' or 'expense'",
    );
  }

  static PaymentMethod parseMethod(Object? value) {
    if (value == null) return PaymentMethod.unspecified;
    if (value is PaymentMethod) return value;
    if (value is! String) {
      throw const TransactionValidationException(
        'method must be one of: cash, online, upi, card, other, unspecified',
      );
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return PaymentMethod.unspecified;
    final normalized = trimmed.toLowerCase();
    for (final method in PaymentMethod.values) {
      if (method.name == normalized) return method;
    }
    throw const TransactionValidationException(
      'method must be one of: cash, online, upi, card, other, unspecified',
    );
  }

  static String? normalizeCategory(Object? value) =>
      _normalizeOptionalString(
        value,
        field: 'category',
        maxLength: maxCategoryLength,
      );

  /// Deterministic fallback for a newly recorded transaction whose caller
  /// omitted a category: infer one only when the description clearly names
  /// a known kind of spend/income, otherwise leave it uncategorized (null).
  /// Names reuse categories already used across the codebase and tests
  /// ('Food', 'Travel', 'Salary'); there is no seeded taxonomy to extend.
  static String? inferCategory({
    required TransactionType type,
    String? description,
  }) {
    final text = description?.trim().toLowerCase();
    if (text == null || text.isEmpty) return null;
    bool mentions(List<String> keywords) => keywords.any(
          (keyword) => RegExp(r'\b' + keyword + r'\b').hasMatch(text),
        );
    if (type == TransactionType.income) {
      return mentions(const [
        'salary',
        'payroll',
        'wages',
        'wage',
        'pay',
        'stipend',
      ])
          ? 'Salary'
          : null;
    }
    if (mentions(const [
      'lunch',
      'dinner',
      'breakfast',
      'brunch',
      'coffee',
      'groceries',
      'grocery',
      'food',
      'meal',
      'meals',
      'snack',
      'snacks',
      'restaurant',
      'cafe',
      'tiffin',
    ])) {
      return 'Food';
    }
    if (mentions(const [
      'cab',
      'taxi',
      'fuel',
      'petrol',
      'diesel',
      'uber',
      'ola',
      'metro',
      'bus',
      'train',
      'flight',
      'rickshaw',
    ])) {
      return 'Travel';
    }
    return null;
  }

  static String? normalizePerson(Object? value) =>
      _normalizeOptionalString(
        value,
        field: 'person',
        maxLength: maxPersonLength,
      );

  static String? normalizePlace(Object? value) =>
      _normalizeOptionalString(
        value,
        field: 'place',
        maxLength: maxPlaceLength,
      );

  static String? normalizeDescription(Object? value) =>
      _normalizeOptionalString(
        value,
        field: 'description',
        maxLength: maxDescriptionLength,
      );

  static String? _normalizeOptionalString(
    Object? value, {
    required String field,
    required int maxLength,
  }) {
    if (value == null) return null;
    if (value is! String) {
      throw TransactionValidationException('$field must be a string');
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      throw TransactionValidationException(
        '$field must be at most $maxLength characters',
      );
    }
    return trimmed;
  }

  static List<String> normalizeTags(Object? value) {
    if (value == null) return [];
    if (value is! List) {
      throw const TransactionValidationException('tags must be a list');
    }
    final seen = <String>{};
    final result = <String>[];
    for (final entry in value) {
      if (entry is! String) {
        throw const TransactionValidationException(
          'each tag must be a string',
        );
      }
      final trimmed = entry.trim();
      if (trimmed.isEmpty) {
        throw const TransactionValidationException('tags cannot be empty');
      }
      if (trimmed.length > maxTagLength) {
        throw const TransactionValidationException(
          'each tag must be at most $maxTagLength characters',
        );
      }
      if (seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
    if (result.length > maxTags) {
      throw const TransactionValidationException(
        'at most $maxTags tags are allowed',
      );
    }
    return result;
  }

  static DateTime parseTimestamp(Object? value, {required String field}) {
    if (value is DateTime) return value.toUtc();
    if (value is String) {
      final trimmed = value.trim();
      final parsed = trimmed.isEmpty ? null : DateTime.tryParse(trimmed);
      if (parsed == null) {
        throw TransactionValidationException(
          '$field must be a valid ISO-8601 timestamp',
        );
      }
      return parsed.toUtc();
    }
    throw TransactionValidationException(
      '$field must be an ISO-8601 timestamp string or DateTime',
    );
  }

  static String formatTimestamp(DateTime value) =>
      value.toUtc().toIso8601String();

  static String generateId(DateTime now) {
    final micros = now.toUtc().microsecondsSinceEpoch;
    final random = Random.secure();
    final bytes = List<int>.generate(4, (_) => random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'txn_${micros.toRadixString(36)}_$hex';
  }
}
