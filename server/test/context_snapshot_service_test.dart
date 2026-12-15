import 'dart:io';

import 'package:sky_server/src/application/context_snapshot_service.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late DriftSessionRepository sessions;
  late DriftTransactionRepository transactions;
  late Directory docsDir;

  setUp(() {
    db = AppDatabase.memory();
    sessions = DriftSessionRepository(db);
    transactions = DriftTransactionRepository(db);
    docsDir = Directory.systemTemp.createTempSync('sky_snapshot_docs_');
  });

  tearDown(() async {
    await db.close();
    if (docsDir.existsSync()) docsDir.deleteSync(recursive: true);
  });

  Future<void> addTx({
    required String id,
    required int amountMinor,
    required DateTime occurredAt,
    TransactionType type = TransactionType.expense,
    String? category,
  }) =>
      transactions.insert(FinanceTransaction(
        id: id,
        type: type,
        amountMinor: amountMinor,
        category: category,
        occurredAt: occurredAt.toUtc(),
        createdAt: occurredAt.toUtc(),
        updatedAt: occurredAt.toUtc(),
      ));

  test('empty database returns empty snapshot', () async {
    final service = ContextSnapshotService(
      sessions,
      transactions,
      DocumentTools(root: docsDir.path),
      now: () => DateTime.utc(2026, 3, 10, 12),
    );
    final snap = await service.build();
    expect(snap.activeSession, isNull);
    expect(snap.todayExpenseMinor, 0);
    expect(snap.todayIncomeMinor, 0);
    expect(snap.weekExpenseMinor, 0);
    expect(snap.weekIncomeMinor, 0);
    expect(snap.monthExpenseMinor, 0);
    expect(snap.monthIncomeMinor, 0);
    expect(snap.lastMonthExpenseMinor, 0);
    expect(snap.lastMonthIncomeMinor, 0);
    expect(snap.recentTransactions, isEmpty);
    expect(snap.documents, isEmpty);
    expect(snap.documentCount, 0);
  });

  test(
      'snapshot includes timer, local day/week/month/last month totals, recent and docs',
      () async {
    final now = DateTime.utc(2026, 3, 10, 12);
    final local = now.toLocal();
    final todayLate = DateTime(local.year, local.month, local.day, 23, 30);
    final todayEarly = DateTime(local.year, local.month, local.day, 0, 5);
    final yesterday = DateTime(local.year, local.month, local.day - 1, 12);
    final monthStart = DateTime(local.year, local.month, 1, 9);
    final previousMonth = DateTime(local.year, local.month, 0, 12);

    await sessions.insert(Session(
      id: 'sess_1',
      startedAt: todayEarly.toUtc(),
      description: 'Deep work',
      category: 'study',
      tags: const ['focus'],
      createdAt: now,
      updatedAt: now,
    ));
    await addTx(
      id: 't1',
      amountMinor: 25050,
      occurredAt: todayLate,
      category: 'Food',
    );
    await addTx(
      id: 't2',
      amountMinor: 50000,
      occurredAt: todayEarly,
      type: TransactionType.income,
      category: 'Salary',
    );
    await addTx(id: 't3', amountMinor: 1000, occurredAt: yesterday);
    await addTx(id: 't4', amountMinor: 2000, occurredAt: monthStart);
    await addTx(id: 't5', amountMinor: 3000, occurredAt: previousMonth);
    await addTx(
      id: 't6',
      amountMinor: 7000,
      occurredAt: previousMonth,
      type: TransactionType.income,
    );
    await addTx(
      id: 't_deleted',
      amountMinor: 9999,
      occurredAt: todayLate,
    );
    await transactions.softDelete('t_deleted', now);

    File('${docsDir.path}/a.md').writeAsStringSync('# A');
    File('${docsDir.path}/b.txt').writeAsStringSync('B');
    final service = ContextSnapshotService(
      sessions,
      transactions,
      DocumentTools(root: docsDir.path),
      now: () => now,
    );
    final snap = await service.build();
    expect(snap.activeSession, isNotNull);
    expect(snap.activeSession!.id, 'sess_1');
    expect(snap.activeSession!.category, 'study');
    expect(snap.activeSession!.description, 'Deep work');
    expect(snap.todayExpenseMinor, 25050);
    expect(snap.todayIncomeMinor, 50000);
    expect(snap.weekExpenseMinor, 25050 + 1000);
    expect(snap.weekIncomeMinor, 50000);
    expect(snap.monthExpenseMinor, 25050 + 1000 + 2000);
    expect(snap.monthIncomeMinor, 50000);
    expect(snap.lastMonthExpenseMinor, 3000);
    expect(snap.lastMonthIncomeMinor, 7000);
    expect(snap.documentCount, 2);
    expect(snap.documents, ['a.md', 'b.txt']);
  });

  test('recent transactions are the newest five non-deleted rows', () async {
    final base = DateTime.utc(2026, 3, 10, 10);
    for (var i = 0; i < 7; i++) {
      await addTx(
        id: 'tx_$i',
        amountMinor: 100 + i,
        occurredAt: base.add(Duration(minutes: i)),
      );
    }
    await addTx(
      id: 'tx_deleted',
      amountMinor: 999,
      occurredAt: base.add(const Duration(minutes: 99)),
    );
    await transactions.softDelete('tx_deleted', base);
    final service = ContextSnapshotService(
      sessions,
      transactions,
      DocumentTools(root: docsDir.path),
      now: () => base,
    );
    final snap = await service.build();
    expect(snap.recentTransactions, hasLength(5));
    expect(
      snap.recentTransactions.map((tx) => tx.id),
      ['tx_6', 'tx_5', 'tx_4', 'tx_3', 'tx_2'],
    );
  });
}
