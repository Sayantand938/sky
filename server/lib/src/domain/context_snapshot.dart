import 'session.dart';
import 'transaction.dart';

class ContextSnapshot {
  const ContextSnapshot({
    this.activeSession,
    required this.todayExpenseMinor,
    required this.todayIncomeMinor,
    required this.weekExpenseMinor,
    required this.weekIncomeMinor,
    required this.monthExpenseMinor,
    required this.monthIncomeMinor,
    required this.lastMonthExpenseMinor,
    required this.lastMonthIncomeMinor,
    required this.recentTransactions,
    required this.documents,
    required this.documentCount,
  });

  final Session? activeSession;
  final int todayExpenseMinor;
  final int todayIncomeMinor;
  final int weekExpenseMinor;
  final int weekIncomeMinor;
  final int monthExpenseMinor;
  final int monthIncomeMinor;
  final int lastMonthExpenseMinor;
  final int lastMonthIncomeMinor;
  final List<FinanceTransaction> recentTransactions;
  final List<String> documents;
  final int documentCount;
}
