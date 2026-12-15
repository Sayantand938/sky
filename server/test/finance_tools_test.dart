import 'dart:convert';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/repositories.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

part 'finance_tools_test_a.dart';
part 'finance_tools_test_b.dart';
part 'finance_tools_test_c.dart';

Map<String, Object?> _decode(String raw) =>
    jsonDecode(raw) as Map<String, Object?>;

Map<String, Object?> _transaction(Map<String, Object?> result) =>
    (result['transaction'] as Map).cast<String, Object?>();

List<Map<String, Object?>> _transactions(Map<String, Object?> result) =>
    (result['transactions'] as List)
        .map((entry) => (entry as Map).cast<String, Object?>())
        .toList();

class _ThrowingRepository implements TransactionRepository {
  @override
  Future<FinanceTransaction?> findById(String id) async =>
      throw StateError('boom');

  @override
  Future<List<FinanceTransaction>> list(TransactionQuery query) async =>
      throw StateError('boom');

  @override
  Future<void> insert(FinanceTransaction transaction) async =>
      throw StateError('boom');

  @override
  Future<void> update(FinanceTransaction transaction) async =>
      throw StateError('boom');

  @override
  Future<void> softDelete(String id, DateTime deletedAt) async =>
      throw StateError('boom');

  @override
  Future<void> restore(String id, DateTime updatedAt) async =>
      throw StateError('boom');

  @override
  Future<TransactionSummary> summary({DateTime? from, DateTime? to}) async =>
      throw StateError('boom');

  @override
  Future<TransactionGroupSummary> summarize({
    DateTime? from,
    DateTime? to,
    TransactionType? type,
    required String groupBy,
    int limit = 20,
  }) async =>
      throw StateError('boom');
}

late AppDatabase db;
late TransactionRepository repository;
late DateTime current;
late Map<String, AssistantTool> tools;

FinanceTools build() => FinanceTools(repository, now: () => current);

Map<String, AssistantTool> byName(List<AssistantTool> list) => {
      for (final tool in list) tool.name: tool,
    };

const legacyOps = {
  'record_expense': 'record_expense',
  'record_income': 'record_income',
  'list_transactions': 'list',
  'update_transaction': 'update',
  'delete_transaction': 'delete',
  'restore_transaction': 'restore',
  'get_balance': 'balance',
};

Future<Map<String, Object?>> call(
  String name, [
  Map<String, Object?> arguments = const {},
]) async {
  final op = legacyOps[name];
  final raw = op == null
      ? await tools[name]!.call(arguments)
      : await tools['finance']!.call({'op': op, ...arguments});
  return _decode(raw);
}

Future<Map<String, Object?>> recordExpense(
  int amountMinor, {
  Map<String, Object?> extra = const {},
}) =>
    call('record_expense', {'amountMinor': amountMinor, ...extra});

void main() {
  setUp(() {
    db = AppDatabase.memory();
    repository = DriftTransactionRepository(db);
    current = DateTime.utc(2026, 1, 1, 10);
    tools = byName(build().tools);
  });

  tearDown(() async {
    await db.close();
  });
  _registerFinanceCore();
  _registerFinanceListing();
  _registerFinanceMutations();
}
