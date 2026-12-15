import 'dart:convert';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository repo;
  late AssistantTool tool;
  late DateTime current;

  setUp(() {
    db = AppDatabase.memory();
    repo = DriftTransactionRepository(db);
    current = DateTime.utc(2026, 1, 15, 10);
    tool = FinanceTools(repo, now: () => current).tools.single;
  });
  tearDown(() => db.close());

  Future<Map<String, Object?>> call(Map<String, Object?> args) async =>
      jsonDecode(await tool.call(args)) as Map<String, Object?>;

  Future<void> add({
    required String id,
    required int amountMinor,
    TransactionType type = TransactionType.expense,
    String? category,
    String? person,
    String? place,
    String? method,
    required DateTime occurredAt,
    bool deleted = false,
  }) async {
    await repo.insert(FinanceTransaction(
      id: id,
      type: type,
      amountMinor: amountMinor,
      category: category,
      person: person,
      place: place,
      method: method == null
          ? PaymentMethod.unspecified
          : FinanceRules.parseMethod(method),
      occurredAt: occurredAt,
      createdAt: occurredAt,
      updatedAt: occurredAt,
    ));
    if (deleted) await repo.softDelete(id, current);
  }

  test('summarize groups by every supported dimension with paise integers',
      () async {
    await add(
      id: 't1',
      amountMinor: 1000,
      category: 'Food',
      person: 'Asha',
      place: 'Cafe',
      method: 'upi',
      occurredAt: DateTime.utc(2026, 1, 2, 10),
    );
    await add(
      id: 't2',
      amountMinor: 500,
      category: 'Food',
      person: 'Asha',
      place: 'Home',
      method: 'cash',
      occurredAt: DateTime.utc(2026, 1, 2, 12),
    );
    await add(
      id: 't3',
      amountMinor: 700,
      type: TransactionType.income,
      category: 'Salary',
      occurredAt: DateTime.utc(2026, 2, 1, 9),
    );
    await add(
      id: 't_deleted',
      amountMinor: 9999,
      category: 'Food',
      occurredAt: DateTime.utc(2026, 1, 2, 12),
      deleted: true,
    );

    final byCategory = await call({
      'op': 'summarize',
      'groupBy': 'category',
      'type': 'expense',
    });
    expect(byCategory['groupBy'], 'category');
    expect(byCategory['columns'], ['key', 'count', 'totalMinor']);
    expect(byCategory['rows'], [
      {'key': 'Food', 'count': 2, 'totalMinor': 1500},
    ]);
    expect(byCategory['totalMinor'], 1500);
    expect(byCategory['truncated'], false);

    final byMethod = await call({
      'op': 'summarize',
      'groupBy': 'method',
    });
    final methodRows = byMethod['rows'] as List;
    expect(
      methodRows,
      containsAll([
        {'key': 'upi', 'count': 1, 'totalMinor': 1000},
        {'key': 'cash', 'count': 1, 'totalMinor': 500},
        {'key': 'unspecified', 'count': 1, 'totalMinor': 700},
      ]),
    );

    final byMonth = await call({'op': 'summarize', 'groupBy': 'month'});
    expect(
      byMonth['rows'],
      [
        {'key': '2026-01', 'count': 2, 'totalMinor': 1500},
        {'key': '2026-02', 'count': 1, 'totalMinor': 700},
      ],
    );

    final byDay = await call({
      'op': 'summarize',
      'groupBy': 'day',
      'from': '2026-01-01T00:00:00Z',
      'to': '2026-01-03T00:00:00Z',
    });
    expect(
      byDay['rows'],
      [
        {'key': '2026-01-02', 'count': 2, 'totalMinor': 1500},
      ],
    );

    final byPerson = await call({'op': 'summarize', 'groupBy': 'person'});
    expect(
      (byPerson['rows'] as List).any((row) =>
          row['key'] == 'Asha' &&
          row['count'] == 2 &&
          row['totalMinor'] == 1500),
      isTrue,
    );
    final byPlace = await call({'op': 'summarize', 'groupBy': 'place'});
    expect(
      (byPlace['rows'] as List).any((row) =>
          row['key'] == 'Cafe' &&
          row['count'] == 1 &&
          row['totalMinor'] == 1000),
      isTrue,
    );
  });

  test('summarize respects limit/truncated and rejects invalid params',
      () async {
    for (var i = 0; i < 5; i++) {
      await add(
        id: 'tx_$i',
        amountMinor: 100 * (i + 1),
        category: 'Cat$i',
        occurredAt: DateTime.utc(2026, 1, 2),
      );
    }
    final limited = await call({
      'op': 'summarize',
      'groupBy': 'category',
      'limit': 2,
    });
    expect(limited['rows'], hasLength(2));
    expect(limited['truncated'], true);
    expect(limited['totalMinor'], 1500);

    for (final args in <Map<String, Object?>>[
      {'op': 'summarize'},
      {'op': 'summarize', 'groupBy': 'bogus'},
      {'op': 'summarize', 'groupBy': 'category', 'limit': '2'},
      {'op': 'summarize', 'groupBy': 'category', 'from': 'bad'},
      {
        'op': 'summarize',
        'groupBy': 'category',
        'from': '2026-01-03T00:00:00Z',
        'to': '2026-01-01T00:00:00Z',
      },
    ]) {
      final result = await call(args);
      expect(result['error'], isA<String>(), reason: '$args');
    }
  });
}
