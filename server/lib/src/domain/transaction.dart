import 'dart:math';

part 'transaction_rules.dart';

const Object _unset = Object();

enum TransactionType { income, expense }

enum PaymentMethod { cash, online, upi, card, other, unspecified }

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.type,
    required this.amountMinor,
    this.category,
    this.person,
    this.place,
    this.method = PaymentMethod.unspecified,
    this.description,
    this.tags = const [],
    required this.occurredAt,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final TransactionType type;

  /// Positive amount in paise.
  final int amountMinor;
  final String? category;
  final String? person;
  final String? place;
  final PaymentMethod method;
  final String? description;
  final List<String> tags;

  /// Always UTC.
  final DateTime occurredAt;

  /// Always UTC when present.
  final DateTime? deletedAt;

  /// Always UTC.
  final DateTime createdAt;

  /// Always UTC.
  final DateTime updatedAt;

  bool get isDeleted => deletedAt != null;

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'amountMinor': amountMinor,
        'amountDisplay': FinanceRules.formatInr(amountMinor),
        'category': category,
        'person': person,
        'place': place,
        'method': method.name,
        'description': description,
        'tags': List<String>.unmodifiable(tags),
        'occurredAt': FinanceRules.formatTimestamp(occurredAt),
        'deletedAt':
            deletedAt == null ? null : FinanceRules.formatTimestamp(deletedAt!),
        'createdAt': FinanceRules.formatTimestamp(createdAt),
        'updatedAt': FinanceRules.formatTimestamp(updatedAt),
        'isDeleted': isDeleted,
      };

  FinanceTransaction copyWith({
    String? id,
    TransactionType? type,
    int? amountMinor,
    Object? category = _unset,
    Object? person = _unset,
    Object? place = _unset,
    PaymentMethod? method,
    Object? description = _unset,
    List<String>? tags,
    DateTime? occurredAt,
    Object? deletedAt = _unset,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      FinanceTransaction(
        id: id ?? this.id,
        type: type ?? this.type,
        amountMinor: amountMinor ?? this.amountMinor,
        category:
            identical(category, _unset) ? this.category : (category as String?),
        person: identical(person, _unset) ? this.person : (person as String?),
        place: identical(place, _unset) ? this.place : (place as String?),
        method: method ?? this.method,
        description: identical(description, _unset)
            ? this.description
            : (description as String?),
        tags: tags ?? this.tags,
        occurredAt: occurredAt ?? this.occurredAt,
        deletedAt:
            identical(deletedAt, _unset) ? this.deletedAt : (deletedAt as DateTime?),
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

class TransactionQuery {
  const TransactionQuery({
    this.from,
    this.to,
    this.type,
    this.category,
    this.person,
    this.place,
    this.method,
    this.tag,
    this.includeDeleted = false,
    this.limit = 50,
  });

  /// Inclusive UTC bound.
  final DateTime? from;

  /// Exclusive UTC bound.
  final DateTime? to;
  final TransactionType? type;
  final String? category;
  final String? person;
  final String? place;
  final PaymentMethod? method;
  final String? tag;
  final bool includeDeleted;
  final int limit;
}

class TransactionSummary {
  const TransactionSummary({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.balanceMinor,
    required this.count,
  });

  final int incomeMinor;
  final int expenseMinor;
  final int balanceMinor;
  final int count;

  Map<String, Object?> toJson() => {
        'incomeMinor': incomeMinor,
        'expenseMinor': expenseMinor,
        'balanceMinor': balanceMinor,
        'incomeDisplay': FinanceRules.formatInr(incomeMinor),
        'expenseDisplay': FinanceRules.formatInr(expenseMinor),
        'balanceDisplay': FinanceRules.formatInr(balanceMinor),
        'count': count,
      };
}

class TransactionGroup {
  const TransactionGroup({
    required this.key,
    required this.count,
    required this.totalMinor,
  });

  final String key;
  final int count;
  final int totalMinor;

  Map<String, Object?> toJson() => {
        'key': key,
        'count': count,
        'totalMinor': totalMinor,
        'totalDisplay': FinanceRules.formatInr(totalMinor),
      };
}

class TransactionGroupSummary {
  const TransactionGroupSummary({
    required this.groupBy,
    required this.rows,
    required this.totalMinor,
    required this.truncated,
  });

  final String groupBy;
  final List<TransactionGroup> rows;
  final int totalMinor;
  final bool truncated;
}

class TransactionValidationException implements Exception {
  const TransactionValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}
