import 'package:drift/drift.dart';

import '../domain/config.dart';
import '../domain/repositories.dart';
import '../domain/transaction.dart';
import 'database.dart';
import 'row_codec.dart';

class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository(this._db);

  final AppDatabase _db;

  FinanceTransaction _toDomain(TransactionRow row) => FinanceTransaction(
        id: row.id,
        type: FinanceRules.parseType(row.type),
        amountMinor: row.amountMinor,
        category: row.category,
        person: row.person,
        place: row.place,
        method: FinanceRules.parseMethod(row.method),
        description: row.description,
        tags: decodeTags(row.tags),
        occurredAt: DateTime.parse(row.occurredAt).toUtc(),
        deletedAt:
            row.deletedAt == null ? null : DateTime.parse(row.deletedAt!).toUtc(),
        createdAt: DateTime.parse(row.createdAt).toUtc(),
        updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      );

  @override
  Future<FinanceTransaction?> findById(String id) async {
    final row = await (_db.select(_db.transactions)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<List<FinanceTransaction>> list(TransactionQuery query) async {
    final select = _db.select(_db.transactions);
    if (query.from != null) {
      final from = FinanceRules.formatTimestamp(query.from!);
      select.where((t) => t.occurredAt.isBiggerOrEqualValue(from));
    }
    if (query.to != null) {
      final to = FinanceRules.formatTimestamp(query.to!);
      select.where((t) => t.occurredAt.isSmallerThanValue(to));
    }
    if (query.type != null) {
      select.where((t) => t.type.equals(query.type!.name));
    }
    if (!query.includeDeleted) {
      select.where((t) => t.deletedAt.isNull());
    }
    select.orderBy([
      (t) => OrderingTerm.desc(t.occurredAt),
      (t) => OrderingTerm.desc(t.id),
    ]);

    var transactions = (await select.get()).map(_toDomain).toList();

    if (query.category != null) {
      final category = query.category!.trim().toLowerCase();
      transactions = transactions
          .where((tx) => tx.category?.toLowerCase() == category)
          .toList();
    }
    if (query.person != null) {
      final person = query.person!.trim().toLowerCase();
      transactions = transactions
          .where((tx) => tx.person?.toLowerCase() == person)
          .toList();
    }
    if (query.place != null) {
      final place = query.place!.trim().toLowerCase();
      transactions = transactions
          .where((tx) => tx.place?.toLowerCase() == place)
          .toList();
    }
    if (query.method != null) {
      transactions =
          transactions.where((tx) => tx.method == query.method).toList();
    }
    if (query.tag != null) {
      final tag = query.tag!.trim();
      if (tag.isEmpty) return [];
      transactions =
          transactions.where((tx) => tx.tags.contains(tag)).toList();
    }

    final limit = query.limit <= 0
        ? AppConfig.listDefaultLimit
        : (query.limit > AppConfig.listMaxLimit
            ? AppConfig.listMaxLimit
            : query.limit);
    return transactions.take(limit).toList();
  }

  @override
  Future<void> insert(FinanceTransaction transaction) async {
    await _db.into(_db.transactions).insert(
          TransactionsCompanion.insert(
            id: transaction.id,
            type: transaction.type.name,
            amountMinor: transaction.amountMinor,
            category: Value(transaction.category),
            person: Value(transaction.person),
            place: Value(transaction.place),
            method: Value(transaction.method.name),
            description: Value(transaction.description),
            tags: Value(encodeTags(transaction.tags)),
            occurredAt: FinanceRules.formatTimestamp(transaction.occurredAt),
            deletedAt:
                Value(formatNullableTimestamp(transaction.deletedAt)),
            createdAt: FinanceRules.formatTimestamp(transaction.createdAt),
            updatedAt: FinanceRules.formatTimestamp(transaction.updatedAt),
          ),
        );
  }

  @override
  Future<void> update(FinanceTransaction transaction) async {
    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(transaction.id)))
        .write(
      TransactionsCompanion(
        type: Value(transaction.type.name),
        amountMinor: Value(transaction.amountMinor),
        category: Value(transaction.category),
        person: Value(transaction.person),
        place: Value(transaction.place),
        method: Value(transaction.method.name),
        description: Value(transaction.description),
        tags: Value(encodeTags(transaction.tags)),
        occurredAt: Value(FinanceRules.formatTimestamp(transaction.occurredAt)),
        deletedAt: Value(formatNullableTimestamp(transaction.deletedAt)),
        createdAt: Value(FinanceRules.formatTimestamp(transaction.createdAt)),
        updatedAt: Value(FinanceRules.formatTimestamp(transaction.updatedAt)),
      ),
    );
  }

  @override
  Future<void> softDelete(String id, DateTime deletedAt) async {
    final timestamp = FinanceRules.formatTimestamp(deletedAt);
    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(id)))
        .write(
      TransactionsCompanion(
        deletedAt: Value(timestamp),
        updatedAt: Value(timestamp),
      ),
    );
  }

  @override
  Future<void> restore(String id, DateTime updatedAt) async {
    await (_db.update(_db.transactions)
          ..where((t) => t.id.equals(id)))
        .write(
      TransactionsCompanion(
        deletedAt: const Value<String?>(null),
        updatedAt: Value(FinanceRules.formatTimestamp(updatedAt)),
      ),
    );
  }

  @override
  Future<TransactionSummary> summary({DateTime? from, DateTime? to}) async {
    final where = <String>['deleted_at IS NULL'];
    final whereVariables = <Variable<Object>>[];
    if (from != null) {
      where.add('occurred_at >= ?');
      whereVariables.add(Variable<String>(FinanceRules.formatTimestamp(from)));
    }
    if (to != null) {
      where.add('occurred_at < ?');
      whereVariables.add(Variable<String>(FinanceRules.formatTimestamp(to)));
    }
    final sql = 'SELECT '
        'COALESCE(SUM(CASE WHEN type = ? THEN amount_minor ELSE 0 END), 0) '
        'AS income_minor, '
        'COALESCE(SUM(CASE WHEN type = ? THEN amount_minor ELSE 0 END), 0) '
        'AS expense_minor, '
        'COUNT(*) AS count '
        'FROM transactions WHERE ${where.join(' AND ')}';
    final variables = <Variable<Object>>[
      Variable<String>(TransactionType.income.name),
      Variable<String>(TransactionType.expense.name),
      ...whereVariables,
    ];
    final row =
        await _db.customSelect(sql, variables: variables).getSingle();
    final income = (row.data['income_minor'] as num).toInt();
    final expense = (row.data['expense_minor'] as num).toInt();
    final count = (row.data['count'] as num).toInt();
    return TransactionSummary(
      incomeMinor: income,
      expenseMinor: expense,
      balanceMinor: income - expense,
      count: count,
    );
  }

  @override
  Future<TransactionGroupSummary> summarize({
    DateTime? from,
    DateTime? to,
    TransactionType? type,
    required String groupBy,
    int limit = AppConfig.summarizeDefaultLimit,
  }) async {
    final String expression;
    switch (groupBy) {
      case 'category':
        expression =
            "COALESCE(NULLIF(TRIM(category), ''), '(none)')";
      case 'person':
        expression = "COALESCE(NULLIF(TRIM(person), ''), '(none)')";
      case 'place':
        expression = "COALESCE(NULLIF(TRIM(place), ''), '(none)')";
      case 'method':
        expression = 'method';
      case 'month':
        expression = 'substr(occurred_at, 1, 7)';
      case 'day':
        expression = 'substr(occurred_at, 1, 10)';
      default:
        throw ArgumentError.value(groupBy, 'groupBy');
    }
    final where = <String>['deleted_at IS NULL'];
    final whereVariables = <Variable<Object>>[];
    if (from != null) {
      where.add('occurred_at >= ?');
      whereVariables.add(Variable<String>(FinanceRules.formatTimestamp(from)));
    }
    if (to != null) {
      where.add('occurred_at < ?');
      whereVariables.add(Variable<String>(FinanceRules.formatTimestamp(to)));
    }
    if (type != null) {
      where.add('type = ?');
      whereVariables.add(Variable<String>(type.name));
    }
    final whereSql = where.join(' AND ');
    final cappedLimit = limit < 1
        ? 1
        : (limit > AppConfig.summarizeMaxLimit
            ? AppConfig.summarizeMaxLimit
            : limit);
    final rows = await _db.customSelect(
      'SELECT $expression AS bucket, COUNT(*) AS count, '
      'COALESCE(SUM(amount_minor), 0) AS total_minor '
      'FROM transactions WHERE $whereSql '
      'GROUP BY bucket ORDER BY total_minor DESC, bucket ASC LIMIT ?',
      variables: [
        ...whereVariables,
        Variable<int>(cappedLimit + 1),
      ],
    ).get();
    final totalRow = await _db.customSelect(
      'SELECT COALESCE(SUM(amount_minor), 0) AS total_minor '
      'FROM transactions WHERE $whereSql',
      variables: whereVariables,
    ).getSingle();
    final truncated = rows.length > cappedLimit;
    final groups = <TransactionGroup>[];
    for (final row in rows.take(cappedLimit)) {
      groups.add(TransactionGroup(
        key: (row.data['bucket'] ?? '(none)').toString(),
        count: (row.data['count'] as num).toInt(),
        totalMinor: (row.data['total_minor'] as num).toInt(),
      ));
    }
    return TransactionGroupSummary(
      groupBy: groupBy,
      rows: groups,
      totalMinor: (totalRow.data['total_minor'] as num).toInt(),
      truncated: truncated,
    );
  }
}
