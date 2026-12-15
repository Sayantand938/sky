import 'dart:convert';

import 'session.dart';
import 'transaction.dart';

class ReceiptFormatter {
  ReceiptFormatter({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  static String formatMoney(int paise) {
    final negative = paise < 0;
    final absolute = paise.abs();
    final whole = (absolute ~/ 100).toString();
    final fraction = (absolute % 100).toString().padLeft(2, '0');
    String grouped;
    if (whole.length <= 3) {
      grouped = whole;
    } else {
      final lastThree = whole.substring(whole.length - 3);
      var rest = whole.substring(0, whole.length - 3);
      final parts = <String>[];
      while (rest.length > 2) {
        parts.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) parts.insert(0, rest);
      grouped = '${parts.join(',')},$lastThree';
    }
    return '${negative ? '-' : ''}₹$grouped.$fraction';
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _two(int value) => value.toString().padLeft(2, '0');

  String formatWhen(DateTime value) {
    final local = value.toLocal();
    final now = _now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    final diff = today.difference(day).inDays;
    final hhmm = '${_two(local.hour)}:${_two(local.minute)}';
    if (diff == 0) return 'today $hhmm';
    if (diff == 1) return 'yesterday $hhmm';
    return '${local.day} ${_months[local.month - 1]}';
  }

  Map<String, Object?>? _decode(String? raw) {
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      if (value is Map) {
        return {for (final entry in value.entries) entry.key.toString(): entry.value};
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  String _opOf(String tool, Map<String, Object?> arguments) {
    final op = arguments['op'];
    if (op is String && op.trim().isNotEmpty) return op.trim();
    return tool;
  }

  String _opLabel(String op) => op.replaceAll('_', ' ');

  String formatError(String tool, Map<String, Object?> arguments, String error) =>
      "Couldn't ${_opLabel(_opOf(tool, arguments))}: $error";

  String formatToolResult(
    String tool,
    Map<String, Object?> arguments,
    String resultJson,
  ) {
    final result = _decode(resultJson) ?? <String, Object?>{};
    final error = result['error'];
    if (error is String && error.trim().isNotEmpty) {
      return formatError(tool, arguments, error.trim());
    }
    final op = _opOf(tool, arguments);
    if (tool == 'finance') {
      final tx = _transactionOf(result);
      switch (op) {
        case 'record_expense':
        case 'record_income':
          if (tx != null) {
            final type = (tx['type'] as String?) ?? 'transaction';
            return _line('Recorded', tx, type);
          }
          return 'Recorded transaction.';
        case 'update':
          if (tx != null) return _line('Updated', tx, (tx['type'] as String?) ?? 'transaction');
          return 'Updated transaction.';
        case 'restore':
          if (tx != null) return _line('Restored', tx, (tx['type'] as String?) ?? 'transaction');
          return 'Restored transaction.';
        case 'delete':
          if (tx != null) {
            return _line(
              'Deleted',
              tx,
              (tx['type'] as String?) ?? 'transaction',
              withTime: false,
              bold: false,
            );
          }
          final deleted = result['deleted'];
          if (deleted is String) return 'Deleted transaction $deleted.';
          return 'Deleted transaction.';
        default:
          return 'Done: finance $op.';
      }
    }
    if (tool == 'timer') {
      final session = _sessionOf(result);
      switch (op) {
        case 'start':
          if (session != null) return _sessionLine('Started', session, started: true);
          return 'Started timer.';
        case 'stop':
          if (session != null) return _sessionLine('Stopped', session, stopped: true);
          return 'Stopped timer.';
        case 'update':
          if (session != null) return _sessionLine('Updated', session, started: true);
          return 'Updated timer.';
        case 'delete':
          if (session != null) {
            final category = (session['category'] as String?)?.trim();
            return 'Deleted ${category == null || category.isEmpty ? '' : '**$category** '}timer.';
          }
          return 'Deleted timer.';
        default:
          return 'Done: timer $op.';
      }
    }
    return 'Done: $tool $op.';
  }

  Map<String, Object?>? _transactionOf(Map<String, Object?> result) {
    final tx = result['transaction'];
    if (tx is Map) {
      return {for (final entry in tx.entries) entry.key.toString(): entry.value};
    }
    return null;
  }

  Map<String, Object?>? _sessionOf(Map<String, Object?> result) {
    final session = result['session'];
    if (session is Map) {
      return {for (final entry in session.entries) entry.key.toString(): entry.value};
    }
    return null;
  }

  String _line(
    String verb,
    Map<String, Object?> tx,
    String type, {
    bool withTime = true,
    bool bold = true,
  }) {
    final amount = tx['amountMinor'];
    final amountText = amount is int ? formatMoney(amount) : '₹0.00';
    final amountLabel = bold ? '**$amountText**' : amountText;
    final parts = <String>['$verb $amountLabel $type'];
    final category = tx['category'];
    if (category is String && category.trim().isNotEmpty) parts.add(category.trim());
    if (withTime) {
      final when = DateTime.tryParse((tx['occurredAt'] as String?) ?? '');
      if (when != null) parts.add(formatWhen(when));
    }
    return parts.join(' · ');
  }

  String _sessionLine(String verb, Map<String, Object?> session, {bool started = false, bool stopped = false}) {
    final category = (session['category'] as String?)?.trim();
    final label = category == null || category.isEmpty ? 'timer' : '**$category** timer';
    final parts = <String>['$verb $label'];
    final description = session['description'];
    if (description is String && description.trim().isNotEmpty) {
      parts.add(description.trim());
    }
    final rawTime = started
        ? session['startedAt']
        : stopped
            ? (session['stoppedAt'] ?? session['startedAt'])
            : session['startedAt'];
    if (rawTime is String) {
      final when = DateTime.tryParse(rawTime);
      if (when != null) parts.add(formatWhen(when));
    }
    return parts.join(' · ');
  }

  String parkedDeleteTransaction(FinanceTransaction tx) {
    final parts = <String>[
      'Delete **${formatMoney(tx.amountMinor)}** ${tx.type.name}',
    ];
    final category = tx.category;
    if (category != null && category.trim().isNotEmpty) parts.add(category.trim());
    parts.add(formatWhen(tx.occurredAt));
    return '${parts.join(' · ')}? Use **Confirm** below.';
  }

  String parkedDeleteSession(Session session) {
    final category = session.category.trim();
    final label = category.isEmpty ? 'timer' : '**$category** timer';
    return 'Delete $label? Use **Confirm** below.';
  }

  String parkedGeneric(String tool, Map<String, Object?> arguments) {
    final op = _opLabel(_opOf(tool, arguments));
    return 'Confirm **$tool** $op? Use **Confirm** below.';
  }
}
