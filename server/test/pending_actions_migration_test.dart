import 'dart:io';

import 'package:sky_server/src/domain/chat_message.dart';
import 'package:sky_server/src/domain/pending_action.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/domain/transaction.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/pending_action_repository.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;
import 'package:test/test.dart';

void main() {
  test('upgrades a v3 database file and adds pending_actions', () async {
    final dir = await Directory.systemTemp.createTemp('sky_actions_migration_');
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
        raw.execute('''
          CREATE TABLE transactions (
            id TEXT NOT NULL PRIMARY KEY,
            type TEXT NOT NULL,
            amount_minor INTEGER NOT NULL,
            category TEXT NULL,
            person TEXT NULL,
            place TEXT NULL,
            method TEXT NOT NULL DEFAULT 'unspecified',
            description TEXT NULL,
            tags TEXT NOT NULL DEFAULT '[]',
            occurred_at TEXT NOT NULL,
            deleted_at TEXT NULL,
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
          'CREATE INDEX transactions_occurred_at_idx '
          'ON transactions (occurred_at, id)',
        );
        raw.execute(
          'CREATE INDEX transactions_category_idx ON transactions (category)',
        );
        raw.execute(
          'CREATE INDEX transactions_method_idx ON transactions (method)',
        );
        raw.execute(
          'CREATE VIEW active_transactions AS '
          'SELECT id, type, amount_minor, category, person, place, method, '
          'description, tags, occurred_at, created_at, updated_at '
          'FROM transactions WHERE deleted_at IS NULL',
        );
        raw.execute(
          "INSERT INTO messages (id, role, body, created_at) "
          "VALUES ('m1', 'user', 'hello', '2026-01-01T00:00:00.000Z')",
        );
        raw.execute('PRAGMA user_version = 3');
      } finally {
        raw.close();
      }

      appDb = AppDatabase.file(file);
      final version = await appDb
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, 4);
      final messages = await appDb.select(appDb.messages).get();
      expect(messages.single.id, 'm1');

      final actions = DriftPendingActionRepository(appDb);
      final at = DateTime.utc(2026, 1, 2, 10);
      final action = PendingAction(
        id: 'action_1',
        replyMessageId: 'm1-reply',
        tool: 'finance',
        arguments: const {'op': 'delete', 'id': 'txn_1'},
        summary: 'Delete **₹250.00** expense · Food? Use **Confirm** below.',
        status: PendingActionStatus.pending,
        createdAt: at,
        expiresAt: at.add(const Duration(minutes: 15)),
      );
      await actions.insert(action);
      final found = await actions.findById('action_1');
      expect(found, isNotNull);
      expect(found!.arguments, {'op': 'delete', 'id': 'txn_1'});
      expect(found.status, PendingActionStatus.pending);
      await actions.resolve(
        'action_1',
        PendingActionStatus.cancelled,
        null,
        at.add(const Duration(minutes: 1)),
      );
      final resolved = await actions.findById('action_1');
      expect(resolved!.status, PendingActionStatus.cancelled);
      expect(resolved.resolvedAt, at.add(const Duration(minutes: 1)));

      final chat = DriftChatRepository(appDb);
      await chat.insertExchange(
        ChatExchange(
          userMessage: ChatMessage(
            id: 'u2',
            role: MessageRole.user,
            text: 'delete',
            createdAt: at,
          ),
          replyMessage: ChatMessage(
            id: 'u2-reply',
            role: MessageRole.bot,
            text: 'ok',
            createdAt: at.add(const Duration(milliseconds: 1)),
          ),
        ),
        actions: [
          PendingAction(
            id: 'action_2',
            replyMessageId: 'u2-reply',
            tool: 'finance',
            arguments: const {'op': 'delete', 'id': 'txn_2'},
            summary: 'Delete transaction? Use **Confirm** below.',
            status: PendingActionStatus.pending,
            createdAt: at,
            expiresAt: at.add(const Duration(minutes: 15)),
          ),
        ],
      );
      expect((await actions.listForMessages(['u2-reply'])), hasLength(1));
      // Existing repositories still work after migration.
      expect(await DriftSessionRepository(appDb).list(const SessionQuery()),
          isEmpty);
      expect(
        await DriftTransactionRepository(appDb).summary(),
        isA<TransactionSummary>(),
      );
    } finally {
      await appDb?.close();
      if (dir.existsSync()) await dir.delete(recursive: true);
    }
  });
}
