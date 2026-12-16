import '../domain/config.dart';
import '../domain/context_snapshot.dart';
import '../domain/document_catalog.dart';
import '../domain/repositories.dart';
import '../domain/transaction.dart';

class ContextSnapshotService {
  ContextSnapshotService(
    this._sessions,
    this._transactions,
    this._documents, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final SessionRepository _sessions;
  final TransactionRepository _transactions;
  final DocumentCatalog _documents;
  final DateTime Function() _now;

  Future<ContextSnapshot> build() async {
    final localNow = _now().toLocal();
    final todayStart = DateTime(
      localNow.year,
      localNow.month,
      localNow.day,
    ).toUtc();
    final tomorrowStart = DateTime(
      localNow.year,
      localNow.month,
      localNow.day + 1,
    ).toUtc();
    final weekStart = DateTime(
      localNow.year,
      localNow.month,
      localNow.day - (localNow.weekday - 1),
    ).toUtc();
    final nextWeekStart = DateTime(
      localNow.year,
      localNow.month,
      localNow.day - (localNow.weekday - 1) + 7,
    ).toUtc();
    final monthStart = DateTime(
      localNow.year,
      localNow.month,
      1,
    ).toUtc();
    final nextMonthStart = DateTime(
      localNow.year,
      localNow.month + 1,
      1,
    ).toUtc();
    final lastMonthStart = DateTime(
      localNow.year,
      localNow.month - 1,
      1,
    ).toUtc();

    final active = await _sessions.findActive();
    final today = await _transactions.summary(
      from: todayStart,
      to: tomorrowStart,
    );
    final week = await _transactions.summary(
      from: weekStart,
      to: nextWeekStart,
    );
    final month = await _transactions.summary(
      from: monthStart,
      to: nextMonthStart,
    );
    final lastMonth = await _transactions.summary(
      from: lastMonthStart,
      to: monthStart,
    );
    final recent = await _transactions.list(
      const TransactionQuery(limit: AppConfig.snapshotRecentTransactions),
    );
    final allPaths = await _documents.listPaths(
      limit: AppConfig.snapshotDocumentListLimit,
    );
    return ContextSnapshot(
      activeSession: active,
      todayExpenseMinor: today.expenseMinor,
      todayIncomeMinor: today.incomeMinor,
      weekExpenseMinor: week.expenseMinor,
      weekIncomeMinor: week.incomeMinor,
      monthExpenseMinor: month.expenseMinor,
      monthIncomeMinor: month.incomeMinor,
      lastMonthExpenseMinor: lastMonth.expenseMinor,
      lastMonthIncomeMinor: lastMonth.incomeMinor,
      recentTransactions: recent,
      documents: allPaths.take(AppConfig.snapshotDocumentsShown).toList(),
      documentCount: allPaths.length,
    );
  }
}
