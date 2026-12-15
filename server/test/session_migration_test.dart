import 'dart:io';

import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;
import 'package:test/test.dart';

void main() {
  test('upgrades a v1 database file and keeps existing messages', () async {
    final dir = await Directory.systemTemp.createTemp('sky_migration_test_');
    final file = File('${dir.path}/sky.sqlite');
    AppDatabase? appDb;
    try {
      final raw = sqlite3.sqlite3.open(file.path);
      try {
        raw.execute('''
          CREATE TABLE messages (
            id TEXT NOT NULL PRIMARY KEY,
            role TEXT NOT NULL,
            body TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        raw.execute(
          "INSERT INTO messages (id, role, body, created_at) "
          "VALUES ('m1', 'user', 'hello', '2026-01-01T00:00:00.000Z')",
        );
        raw.execute('PRAGMA user_version = 1');
      } finally {
        raw.close();
      }

      appDb = AppDatabase.file(file);
      final rows = await appDb.select(appDb.messages).get();
      expect(rows, hasLength(1));
      expect(rows.single.id, 'm1');
      expect(rows.single.body, 'hello');

      final repository = DriftSessionRepository(appDb);
      final start = DateTime.utc(2026, 1, 1, 10);
      final session = Session(
        id: 'sess_migrated',
        startedAt: start,
        description: 'after upgrade',
        category: 'work',
        tags: const ['migration'],
        createdAt: start,
        updatedAt: start,
      );
      await repository.insert(session);

      final found = await repository.findById('sess_migrated');
      expect(found, isNotNull);
      expect(found!.description, 'after upgrade');
      expect(found.category, 'work');
      expect(found.tags, ['migration']);

      final transactions = DriftTransactionRepository(appDb);
      final transaction = FinanceTransaction(
        id: 'txn_migrated',
        type: TransactionType.expense,
        amountMinor: 25050,
        category: 'food',
        occurredAt: start,
        createdAt: start,
        updatedAt: start,
      );
      await transactions.insert(transaction);
      final foundTransaction = await transactions.findById('txn_migrated');
      expect(foundTransaction, isNotNull);
      expect(foundTransaction!.amountMinor, 25050);
      expect(foundTransaction.category, 'food');

      final version = await appDb
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 4);

      final indexes = await appDb
          .customSelect(
            "SELECT name FROM sqlite_master "
            "WHERE type = 'index' AND name LIKE '%_idx'",
          )
          .get();
      final names = indexes.map((row) => row.data['name'] as String).toSet();
      expect(
        names,
        containsAll([
          'messages_created_at_idx',
          'sessions_started_at_idx',
          'sessions_category_idx',
          'sessions_active_idx',
          'transactions_occurred_at_idx',
          'transactions_category_idx',
          'transactions_method_idx',
        ]),
      );

      final views = await appDb
          .customSelect(
            "SELECT name FROM sqlite_master "
            "WHERE type = 'view' AND name = 'active_transactions'",
          )
          .get();
      expect(views, hasLength(1));
    } finally {
      await appDb?.close();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    }
  });
}
