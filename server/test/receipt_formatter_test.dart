import 'dart:convert';

import 'package:sky_server/src/domain/receipt_formatter.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:test/test.dart';

void main() {
  test('formatMoney uses Indian grouping and exact paise', () {
    expect(ReceiptFormatter.formatMoney(0), '₹0.00');
    expect(ReceiptFormatter.formatMoney(5), '₹0.05');
    expect(ReceiptFormatter.formatMoney(100), '₹1.00');
    expect(ReceiptFormatter.formatMoney(99999), '₹999.99');
    expect(ReceiptFormatter.formatMoney(100000), '₹1,000.00');
    expect(ReceiptFormatter.formatMoney(10000000), '₹1,00,000.00');
    expect(ReceiptFormatter.formatMoney(123456789), '₹12,34,567.89');
    expect(ReceiptFormatter.formatMoney(-123456789), '-₹12,34,567.89');
  });

  test('transaction receipts match templates and omit missing optionals', () {
    final now = DateTime(2026, 12, 15, 13, 5);
    final formatter = ReceiptFormatter(now: () => now);
    final expense = FinanceTransaction(
      id: 't1',
      type: TransactionType.expense,
      amountMinor: 25000,
      category: 'Food',
      occurredAt: DateTime(2026, 12, 15, 13, 5).toUtc(),
      createdAt: now,
      updatedAt: now,
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'record_expense'},
        jsonEncode({'transaction': expense.toJson()}),
      ),
      'Recorded **₹250.00** expense · Food · today 13:05',
    );
    final bare = expense.copyWith(
      type: TransactionType.income,
      category: null,
      occurredAt: DateTime(2026, 12, 14, 9).toUtc(),
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'record_income'},
        jsonEncode({'transaction': bare.toJson()}),
      ),
      'Recorded **₹250.00** income · yesterday 09:00',
    );
    final salary = FinanceTransaction(
      id: 't2',
      type: TransactionType.income,
      amountMinor: 5000000,
      category: 'Salary',
      occurredAt: DateTime(2026, 12, 1, 9).toUtc(),
      createdAt: now,
      updatedAt: now,
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'record_income'},
        jsonEncode({'transaction': salary.toJson()}),
      ),
      'Recorded **₹50,000.00** income · Salary · 1 Dec',
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'update'},
        jsonEncode({'transaction': expense.toJson()}),
      ),
      startsWith('Updated **₹250.00** expense · Food · today 13:05'),
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'restore'},
        jsonEncode({'transaction': expense.toJson()}),
      ),
      startsWith('Restored **₹250.00** expense'),
    );
    expect(
      formatter.parkedDeleteTransaction(expense),
      'Delete **₹250.00** expense · Food · today 13:05? Use **Confirm** below.',
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'delete'},
        jsonEncode({'transaction': expense.toJson()}),
      ),
      'Deleted ₹250.00 expense · Food',
    );
    expect(
      formatter.formatToolResult(
        'finance',
        {'op': 'delete', 'id': 'txn_x'},
        jsonEncode({'error': 'Transaction not found: txn_x'}),
      ),
      "Couldn't delete: Transaction not found: txn_x",
    );
  });

  test('timer receipts include present fields only', () {
    final now = DateTime(2026, 12, 15, 13, 5);
    final formatter = ReceiptFormatter(now: () => now);
    final session = Session(
      id: 's1',
      startedAt: DateTime(2026, 12, 15, 13, 5).toUtc(),
      stoppedAt: DateTime(2026, 12, 15, 14, 0).toUtc(),
      description: 'Deep work',
      category: 'study',
      createdAt: now,
      updatedAt: now,
    );
    expect(
      formatter.formatToolResult(
        'timer',
        {'op': 'start'},
        jsonEncode({'session': session.toJson()}),
      ),
      'Started **study** timer · Deep work · today 13:05',
    );
    expect(
      formatter.formatToolResult(
        'timer',
        {'op': 'stop'},
        jsonEncode({'session': session.toJson()}),
      ),
      'Stopped **study** timer · Deep work · today 14:00',
    );
    final bare = session.copyWith(description: null);
    expect(
      formatter.formatToolResult(
        'timer',
        {'op': 'update'},
        jsonEncode({'session': bare.toJson()}),
      ),
      'Updated **study** timer · today 13:05',
    );
    expect(
      formatter.parkedDeleteSession(bare),
      'Delete **study** timer? Use **Confirm** below.',
    );
    expect(
      formatter.formatToolResult(
        'timer',
        {'op': 'delete'},
        jsonEncode({'error': 'Session not found: s1'}),
      ),
      "Couldn't delete: Session not found: s1",
    );
  });
}
