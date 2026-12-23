/// Finance domain types — pure Dart (AGENTS.md rule 1): the
/// immutable records and summary values behind the finance
/// tracker, moved out of the store so domain code never imports
/// infrastructure.
library;

import 'periods.dart';
/// One finance entry (an expense or an income).
class FinanceEntry {
  const FinanceEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.currency,
    required this.category,
    required this.date,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;

  /// 'expense' or 'income'.
  final String type;
  final double amount;
  final String currency;
  final String category;

  /// The day it happened (day precision).
  final DateTime date;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// [note] uses an empty-string sentinel to clear the field; null
  /// leaves every field unchanged.
  FinanceEntry copyWith({
    String? type,
    double? amount,
    String? currency,
    String? category,
    DateTime? date,
    String? note,
    DateTime? updatedAt,
  }) => FinanceEntry(
    id: id,
    type: type ?? this.type,
    amount: amount ?? this.amount,
    currency: currency ?? this.currency,
    category: category ?? this.category,
    date: date ?? this.date,
    note: note == null ? this.note : (note.isEmpty ? null : note),
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'amount': amount,
    'currency': currency,
    'category': category,
    'date': Periods.dayKey(date),
    'note': note,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  static FinanceEntry fromJson(Map<String, dynamic> json) {
    final day = Periods.parseDayKey(json['date'] as String? ?? '');
    if (day == null) {
      throw const FormatException('bad finance entry date');
    }
    return FinanceEntry(
      id: json['id'] as int,
      type: json['type'] as String,
      amount: (json['amount'] as num).toDouble(),
      currency: json['currency'] as String,
      category: json['category'] as String,
      date: day,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

/// Totals over a date range, per currency.
class FinanceSummary {
  const FinanceSummary({
    required this.from,
    required this.to,
    required this.byCurrency,
  });

  final DateTime from;
  final DateTime to;
  final List<CurrencySummary> byCurrency;
}

/// Income, expenses and per-category expense totals in one currency.
class CurrencySummary {
  const CurrencySummary({
    required this.currency,
    required this.income,
    required this.expenses,
    required this.byCategory,
    this.byPeriod = const [],
  });

  final String currency;
  final double income;
  final double expenses;

  /// Expense totals grouped by category.
  final Map<String, double> byCategory;

  /// Per-period totals — filled only when a period group_by
  /// (day/week/month) was requested.
  final List<PeriodSummary> byPeriod;

  double get net => income - expenses;
}

/// Income and expenses within one period (a day/week/month label).
class PeriodSummary {
  const PeriodSummary({
    required this.label,
    required this.income,
    required this.expenses,
  });

  final String label;
  final double income;
  final double expenses;

  double get net => income - expenses;
}
