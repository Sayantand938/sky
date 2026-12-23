// Finance tools — execution (add/list/summary/
// update/delete finance entries).

import '../../domain/periods.dart';
import '../finance_entry_store.dart';
import 'tool_args.dart';
export 'finance_tool_schemas.dart';

/// Executes one finance tool call. Returns null when [name]
/// is not a finance tool — the backend dispatch chain tries
/// the next domain. Tool errors are returned as strings so
/// the model can see them and recover.
Future<String?> executeFinanceTool(
  String name,
  Map<String, dynamic> args,
  FinanceEntryStore? store) async {
  switch (name) {
    case 'add_finance_entry':
      if (store == null) {
        return 'Error: finance tracking is not configured';
      }
      final type = args['type'];
      if (type is! String) {
        return 'Error: type is required ("expense" or "income")';
      }
      final amountRaw = args['amount'];
      final amount = amountRaw is num ? amountRaw.toDouble() : null;
      if (amount == null) return 'Error: numeric amount is required';
      final category = args['category'];
      if (category is! String || category.trim().isEmpty) {
        return 'Error: category is required';
      }
      final dateRaw = args['date'];
      final date = dateRaw == null ? DateTime.now() : dateArg(dateRaw);
      if (date == null) return 'Error: date must be YYYY-MM-DD';
      final currency = args['currency'];
      final note = args['note'];
      final entry = await store.add(
        type: type,
        amount: amount,
        category: category,
        date: date,
        currency:
            currency is String && currency.trim().isNotEmpty
                ? currency
                : FinanceEntryStore.defaultCurrency,
        note: note is String ? note : null,
      );
      return 'Added ${entry.type} #${entry.id}: '
          '${entry.amount.toStringAsFixed(2)} ${entry.currency} '
          '(${entry.category})';

    case 'list_finance_entries':
      if (store == null) {
        return 'Error: finance tracking is not configured';
      }
      final range = ToolRange();
      final rangeError = parseRangeArgs(args, range);
      if (rangeError != null) return rangeError;
      final type = optString(args['type']);
      if (type != null && !FinanceEntryStore.types.contains(type)) {
        return 'Error: type must be "expense" or "income"';
      }
      final entries = await store.query(
        date:
            range.date ??
            (range.from == null ? DateTime.now() : null),
        from: range.from,
        to: range.to,
        type: type,
        category: optString(args['category']),
      );
      if (entries.isEmpty) return 'No finance entries found.';
      const cap = 50;
      final lines =
          entries.take(cap).map((e) {
            final note = e.note == null ? '' : ' - ${e.note}';
            return '#${e.id} ${e.type} '
                '${e.amount.toStringAsFixed(2)} ${e.currency} '
                '(${e.category})$note';
          }).toList();
      if (entries.length > cap) {
        lines.add('... and ${entries.length - cap} more');
      }
      return lines.join('\n');

    case 'finance_summary':
      if (store == null) {
        return 'Error: finance tracking is not configured';
      }
      final from = dateArg(args['from']);
      final to = dateArg(args['to']);
      if (from == null || to == null) {
        return 'Error: from and to are required (YYYY-MM-DD)';
      }
      final groupBy = optString(args['group_by']) ?? 'category';
      final type = optString(args['type']);
      if (type != null && !FinanceEntryStore.types.contains(type)) {
        return 'Error: type must be "expense" or "income"';
      }
      final s = await store.summary(
        from,
        to,
        type: type,
        category: optString(args['category']),
        groupBy: groupBy,
      );
      if (s.byCurrency.isEmpty) {
        return 'No finance entries from ${Periods.dayKey(from)} '
            'to ${Periods.dayKey(to)}.';
      }
      final buffer = StringBuffer(
        '${Periods.dayKey(from)} to ${Periods.dayKey(to)}:\n',
      );
      for (final c in s.byCurrency) {
        buffer.writeln(
          '[${c.currency}] income ${c.income.toStringAsFixed(2)}, '
          'expenses ${c.expenses.toStringAsFixed(2)}, '
          'net ${c.net >= 0 ? '+' : ''}${c.net.toStringAsFixed(2)}',
        );
        final categories = c.byCategory.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (categories.isNotEmpty) {
          buffer.writeln('By category (expenses):');
          for (final cat in categories) {
            buffer.writeln(
              '- ${cat.key}: ${cat.value.toStringAsFixed(2)}',
            );
          }
        }
        if (c.byPeriod.isNotEmpty) {
          buffer.writeln('By $groupBy:');
          for (final p in c.byPeriod) {
            buffer.writeln(
              '- ${p.label}: income ${p.income.toStringAsFixed(2)}, '
              'expenses ${p.expenses.toStringAsFixed(2)}, '
              'net ${p.net >= 0 ? '+' : ''}${p.net.toStringAsFixed(2)}',
            );
          }
        }
      }
      return buffer.toString().trimRight();

    case 'delete_finance_entry':
      if (store == null) {
        return 'Error: finance tracking is not configured';
      }
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final ok = await store.delete(id);
      return ok
          ? 'Deleted finance entry #$id'
          : 'Error: no finance entry #$id';

    case 'update_finance_entry':
      if (store == null) {
        return 'Error: finance tracking is not configured';
      }
      final id = intId(args['id']);
      if (id == null) return 'Error: integer id is required';
      final type = args['type'];
      if (type != null &&
          (type is! String || !FinanceEntryStore.types.contains(type))) {
        return 'Error: type must be "expense" or "income"';
      }
      final amountRaw = args['amount'];
      final amount = amountRaw is num ? amountRaw.toDouble() : null;
      if (amountRaw != null && amount == null) {
        return 'Error: amount must be a number';
      }
      if (amount != null && amount <= 0) {
        return 'Error: amount must be positive';
      }
      final category = args['category'];
      if (category != null &&
          (category is! String || category.trim().isEmpty)) {
        return 'Error: category must be a non-empty string';
      }
      final dateRaw = args['date'];
      final date = dateRaw == null ? null : dateArg(dateRaw);
      if (dateRaw != null && date == null) {
        return 'Error: date must be YYYY-MM-DD';
      }
      final currency = args['currency'];
      if (currency != null &&
          (currency is! String || currency.trim().isEmpty)) {
        return 'Error: currency must be a non-empty string';
      }
      final note = args['note'];
      if (note != null && note is! String) {
        return 'Error: note must be a string';
      }
      final ok = await store.update(
        id,
        type: type as String?,
        amount: amount,
        currency: currency as String?,
        category: category as String?,
        date: date,
        note: note as String?,
      );
      return ok
          ? 'Updated finance entry #$id'
          : 'Error: no finance entry #$id';

    default:
      return null;
  }
}
