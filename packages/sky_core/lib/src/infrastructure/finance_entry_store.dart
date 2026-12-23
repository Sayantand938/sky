import 'dart:convert';
import 'dart:io';

import '../domain/periods.dart';
import 'journal_store.dart';

/// Sky's finance tracker — app-maintained JSON
/// (`memory/finance_entries.json`).
///
/// Structured data with Dart-computed summaries: the model never
/// does money arithmetic itself — it calls the tools and this store
/// answers, so totals are always exact. Entries carry id, type
/// (expense/income), amount, currency, category, note, date (the day
/// it happened), createdAt and updatedAt. The file is plain JSON:
/// human-readable and editable, but never auto-injected into the
/// model's context (only `.md` files are).
class FinanceEntryStore {
  FinanceEntryStore(this.file);

  /// The entries file (the Sky app uses
  /// `memory/finance_entries.json`).
  final File file;

  static const String fileName = 'finance_entries.json';

  /// Valid entry types.
  static const List<String> types = ['expense', 'income'];

  /// Currency used when a tool call does not pass one.
  static const String defaultCurrency = 'INR';

  /// All entries, in file order. A missing file yields an empty list.
  Future<List<FinanceEntry>> loadAll() async {
    final raw = await _readRaw();
    if (raw == null) return [];
    final entries = raw['entries'];
    if (entries is! List) return [];
    return entries
        .whereType<Map<String, dynamic>>()
        .map(FinanceEntry.fromJson)
        .toList();
  }

  /// Adds an entry. [date] defaults to today; [currency] defaults to
  /// [defaultCurrency]. Ids come from a persisted counter, so they
  /// are never reused.
  Future<FinanceEntry> add({
    required String type,
    required double amount,
    required String category,
    DateTime? date,
    String? note,
    String currency = defaultCurrency,
  }) async {
    if (!types.contains(type)) {
      throw ArgumentError('type must be "expense" or "income"');
    }
    if (amount <= 0) {
      throw ArgumentError('amount must be positive');
    }
    if (category.trim().isEmpty) {
      throw ArgumentError('category is required');
    }
    final raw = await _readRaw() ?? {'nextId': 1, 'entries': []};
    final nextId = raw['nextId'] as int? ?? 1;
    final now = DateTime.now();
    final entry = FinanceEntry(
      id: nextId,
      type: type,
      amount: amount,
      currency: currency.trim().isEmpty ? defaultCurrency : currency.trim(),
      category: category.trim(),
      date: date ?? now,
      note: note,
      createdAt: now,
      updatedAt: now,
    );
    final entries = [...raw['entries'] as List? ?? [], entry.toJson()];
    await _write({'nextId': nextId + 1, 'entries': entries});
    return entry;
  }

  /// Updates an entry's fields. Null means "leave unchanged"; an
  /// empty [note] clears it. Returns false when the id does not exist.
  Future<bool> update(
    int id, {
    String? type,
    double? amount,
    String? currency,
    String? category,
    DateTime? date,
    String? note,
  }) async {
    if (type != null && !types.contains(type)) {
      throw ArgumentError('type must be "expense" or "income"');
    }
    if (amount != null && amount <= 0) {
      throw ArgumentError('amount must be positive');
    }
    if (currency != null && currency.trim().isEmpty) {
      throw ArgumentError('currency must not be empty');
    }
    if (category != null && category.trim().isEmpty) {
      throw ArgumentError('category must not be empty');
    }
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(FinanceEntry.fromJson)
            .toList();
    final index = entries.indexWhere((e) => e.id == id);
    if (index == -1) return false;
    entries[index] = entries[index].copyWith(
      type: type,
      amount: amount,
      currency: currency?.trim(),
      category: category?.trim(),
      date: date,
      note: note,
      updatedAt: DateTime.now(),
    );
    await _write({
      'nextId': raw['nextId'],
      'entries': entries.map((e) => e.toJson()).toList(),
    });
    return true;
  }

  /// Deletes an entry. Returns false when the id does not exist.
  Future<bool> delete(int id) async {
    final raw = await _readRaw();
    if (raw == null) return false;
    final entries =
        (raw['entries'] as List? ?? []).whereType<Map<String, dynamic>>().toList();
    final remaining = entries.where((e) => e['id'] != id).toList();
    if (remaining.length == entries.length) return false;
    await _write({'nextId': raw['nextId'], 'entries': remaining});
    return true;
  }

  /// Totals for entries whose date falls in [from]..[to] (inclusive
  /// days, local), grouped per currency. [type] and [category]
  /// filter entries first; [groupBy] adds a per-period breakdown
  /// (day/week/month) alongside the per-category one.
  Future<FinanceSummary> summary(
    DateTime from,
    DateTime to, {
    String? type,
    String? category,
    String groupBy = 'category',
  }) async {
    if (!Periods.groupBys.contains(groupBy)) {
      throw ArgumentError(
        'group_by must be one of ${Periods.groupBys.join(', ')}',
      );
    }
    final startKey = Periods.dayKey(from);
    final endKey = Periods.dayKey(to);
    final income = <String, double>{};
    final expenses = <String, double>{};
    final byCategory = <String, Map<String, double>>{};
    final periodIncome = <String, Map<String, double>>{};
    final periodExpenses = <String, Map<String, double>>{};
    for (final entry in await loadAll()) {
      final key = Periods.dayKey(entry.date);
      if (key.compareTo(startKey) < 0 || key.compareTo(endKey) > 0) {
        continue;
      }
      if (type != null && entry.type != type) continue;
      if (category != null && entry.category != category) continue;
      final period = Periods.isPeriod(groupBy)
          ? Periods.label(entry.date, groupBy)
          : null;
      if (entry.type == 'income') {
        income.update(
          entry.currency,
          (value) => value + entry.amount,
          ifAbsent: () => entry.amount,
        );
        if (period != null) {
          periodIncome
              .putIfAbsent(entry.currency, () => {})
              .update(
                period,
                (value) => value + entry.amount,
                ifAbsent: () => entry.amount,
              );
        }
      } else {
        expenses.update(
          entry.currency,
          (value) => value + entry.amount,
          ifAbsent: () => entry.amount,
        );
        byCategory
            .putIfAbsent(entry.currency, () => {})
            .update(
              entry.category,
              (value) => value + entry.amount,
              ifAbsent: () => entry.amount,
            );
        if (period != null) {
          periodExpenses
              .putIfAbsent(entry.currency, () => {})
              .update(
                period,
                (value) => value + entry.amount,
                ifAbsent: () => entry.amount,
              );
        }
      }
    }
    final currencies = {...income.keys, ...expenses.keys}.toList()..sort();
    return FinanceSummary(
      from: from,
      to: to,
      byCurrency: currencies.map((currency) {
        final labels = <String>{
          ...?periodIncome[currency]?.keys,
          ...?periodExpenses[currency]?.keys,
        }.toList()..sort();
        return CurrencySummary(
          currency: currency,
          income: income[currency] ?? 0,
          expenses: expenses[currency] ?? 0,
          byCategory: byCategory[currency] ?? {},
          byPeriod: labels
              .map(
                (label) => PeriodSummary(
                  label: label,
                  income: periodIncome[currency]?[label] ?? 0,
                  expenses: periodExpenses[currency]?[label] ?? 0,
                ),
              )
              .toList(),
        );
      }).toList(),
    );
  }

  /// Entries matching the given filters. [date] selects a single
  /// day; [from]/[to] select a range (pass both or neither); with
  /// neither, all entries are returned. [type] and [category]
  /// filter further.
  Future<List<FinanceEntry>> query({
    DateTime? date,
    DateTime? from,
    DateTime? to,
    String? type,
    String? category,
  }) async {
    final entries = await loadAll();
    return entries.where((entry) {
      final key = Periods.dayKey(entry.date);
      if (date != null) {
        if (key != Periods.dayKey(date)) return false;
      } else if (from != null && to != null) {
        if (key.compareTo(Periods.dayKey(from)) < 0 ||
            key.compareTo(Periods.dayKey(to)) > 0) {
          return false;
        }
      }
      if (type != null && entry.type != type) return false;
      if (category != null && entry.category != category) return false;
      return true;
    }).toList();
  }

  Future<Map<String, dynamic>?> _readRaw() async {
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<void> _write(Map<String, dynamic> raw) async {
    await file.create(recursive: true);
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(raw),
    );
  }
}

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
    'date': JournalStore.dayKey(date),
    'note': note,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  static FinanceEntry fromJson(Map<String, dynamic> json) {
    final day = JournalStore.parseDayKey(json['date'] as String? ?? '');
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
