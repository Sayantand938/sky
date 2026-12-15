import 'dart:io';

import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;
import 'package:test/test.dart';

void main() {
  test('upgrades a v2 database file and adds finance storage', () async {
    final dir = await Directory.systemTemp.createTemp('sky_finance_migration_');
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
        raw.execute('''
          CREATE TABLE sessions (
            id TEXT NOT NULL PRIMARY KEY,
            started_at TEXT NOT NULL,
            stopped_at TEXT NULL,
            description TEXT NULL,
            category TEXT NOT NULL DEFAULT 'general',
            tags TEXT NOT NULL DEFAULT '[]',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        raw.execute(
          'CREATE INDEX messages_created_at_idx ON messages (created_at, id)',
        );
        raw.execute(
          'CREATE INDEX sessions_started_at_idx ON sessions (started_at, id)',
        );
        raw.execute('CREATE INDEX sessions_category_idx ON sessions (category)');
        raw.execute('CREATE INDEX sessions_active_idx ON sessions (stopped_at)');
        raw.execute(
          "INSERT INTO messages (id, role, body, created_at) "
          "VALUES ('m1', 'user', 'hello', '2026-01-01T00:00:00.000Z')",
        );
        raw.execute(
          "INSERT INTO sessions (id, started_at, stopped_at, description, "
          "category, tags, created_at, updated_at) VALUES "
          "('s1', '2026-01-01T10:00:00.000Z', NULL, 'existing', 'work', "
          "'[\"a\"]', '2026-01-01T10:00:00.000Z', "
          "'2026-01-01T10:00:00.000Z')",
        );
        raw.execute('PRAGMA user_version = 2');
      } finally {
        raw.close();
      }

      appDb = AppDatabase.file(file);
      final version = await appDb
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 4);

      final messages = await appDb.select(appDb.messages).get();
      expect(messages, hasLength(1));
      expect(messages.single.id, 'm1');
      expect(messages.single.body, 'hello');

      final sessions = await appDb.select(appDb.sessions).get();
      expect(sessions, hasLength(1));
      expect(sessions.single.id, 's1');
      expect(sessions.single.description, 'existing');
      expect(sessions.single.category, 'work');

      final repository = DriftTransactionRepository(appDb);
      final at = DateTime.utc(2026, 1, 2, 10);
      await repository.insert(
        FinanceTransaction(
          id: 'txn_active',
          type: TransactionType.expense,
          amountMinor: 25050,
          category: 'Food',
          person: 'Asha',
          place: 'Cafe',
          method: PaymentMethod.upi,
          description: 'lunch',
          tags: const ['work'],
          occurredAt: at,
          createdAt: at,
          updatedAt: at,
        ),
      );
      await repository.insert(
        FinanceTransaction(
          id: 'txn_deleted',
          type: TransactionType.income,
          amountMinor: 5000,
          occurredAt: at,
          createdAt: at,
          updatedAt: at,
        ),
      );
      await repository.softDelete('txn_deleted', DateTime.utc(2026, 1, 3));

      final found = await repository.findById('txn_active');
      expect(found, isNotNull);
      expect(found!.amountMinor, 25050);
      expect(found.tags, ['work']);

      final restored = await repository.findById('txn_deleted');
      expect(restored, isNotNull);
      expect(restored!.isDeleted, isTrue);
      await repository.restore('txn_deleted', DateTime.utc(2026, 1, 4));
      expect((await repository.findById('txn_deleted'))!.isDeleted, isFalse);
      await repository.softDelete('txn_deleted', DateTime.utc(2026, 1, 5));

      final summary = await repository.summary(
        from: DateTime.utc(2026, 1, 2),
        to: DateTime.utc(2026, 1, 3),
      );
      expect(summary.expenseMinor, 25050);
      expect(summary.incomeMinor, 0);
      expect(summary.count, 1);

      final views = await appDb
          .customSelect(
            "SELECT name FROM sqlite_master "
            "WHERE type = 'view' AND name = 'active_transactions'",
          )
          .get();
      expect(views, hasLength(1));

      final activeRows =
          await appDb.customSelect('SELECT id FROM active_transactions').get();
      expect(activeRows.map((row) => row.data['id']), ['txn_active']);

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
          'transactions_occurred_at_idx',
          'transactions_category_idx',
          'transactions_method_idx',
        ]),
      );
    } finally {
      await appDb?.close();
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    }
  });
}
