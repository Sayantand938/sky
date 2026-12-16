import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

@DataClassName('MessageRow')
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get role => text()();
  TextColumn get body => text()();

  /// ISO-8601 UTC.
  TextColumn get createdAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SessionRow')
class Sessions extends Table {
  TextColumn get id => text()();
  TextColumn get startedAt => text().named('started_at')();
  TextColumn get stoppedAt => text().nullable().named('stopped_at')();
  TextColumn get description => text().nullable()();
  TextColumn get category => text().withDefault(const Constant('general'))();
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  TextColumn get createdAt => text().named('created_at')();
  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('TransactionRow')
class Transactions extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  IntColumn get amountMinor => integer().named('amount_minor')();
  TextColumn get category => text().nullable()();
  TextColumn get person => text().nullable()();
  TextColumn get place => text().nullable()();
  TextColumn get method => text().withDefault(const Constant('unspecified'))();
  TextColumn get description => text().nullable()();
  TextColumn get tags => text().withDefault(const Constant('[]'))();
  TextColumn get occurredAt => text().named('occurred_at')();
  TextColumn get deletedAt => text().nullable().named('deleted_at')();
  TextColumn get createdAt => text().named('created_at')();
  TextColumn get updatedAt => text().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DataClassName('PendingActionRow')
class PendingActions extends Table {
  TextColumn get id => text()();
  TextColumn get replyMessageId => text().named('reply_message_id')();
  TextColumn get tool => text()();
  TextColumn get argumentsJson => text().named('arguments_json')();
  TextColumn get summary => text()();
  TextColumn get status => text()();
  TextColumn get resultJson => text().nullable().named('result_json')();
  TextColumn get createdAt => text().named('created_at')();
  TextColumn get expiresAt => text().named('expires_at')();
  TextColumn get resolvedAt => text().nullable().named('resolved_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Messages, Sessions, Transactions, PendingActions, Settings])
class AppDatabase extends _$AppDatabase {
  AppDatabase.memory() : super(NativeDatabase.memory());
  AppDatabase.file(File file) : super(NativeDatabase.createInBackground(file));

  static const int currentSchemaVersion = 5;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
          await _createView();
        },
        // Drift does not wrap migrations itself. Without this transaction, a
        // failed step leaves the file half-migrated.
        onUpgrade: (m, from, to) => transaction(() async {
          if (from < 2) {
            await m.createTable(sessions);
          }
          if (from < 3) {
            await m.createTable(transactions);
          }
          if (from < 4) {
            await m.createTable(pendingActions);
          }
          if (from < 5) {
            await customStatement(
              'CREATE TABLE IF NOT EXISTS settings ('
              'key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL)',
            );
          }
          await _createIndexes();
          await _createView();
        }),
      );

  Future<void> _createView() async {
    await customStatement(
      'CREATE VIEW IF NOT EXISTS active_transactions AS '
      'SELECT id, type, amount_minor, category, person, place, method, '
      'description, tags, occurred_at, created_at, updated_at '
      'FROM transactions WHERE deleted_at IS NULL',
    );
  }

  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS messages_created_at_idx '
      'ON messages (created_at, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS sessions_started_at_idx '
      'ON sessions (started_at, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS sessions_category_idx '
      'ON sessions (category)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS sessions_active_idx '
      'ON sessions (stopped_at)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS transactions_occurred_at_idx '
      'ON transactions (occurred_at, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS transactions_category_idx '
      'ON transactions (category)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS transactions_method_idx '
      'ON transactions (method)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS pending_actions_reply_idx '
      'ON pending_actions (reply_message_id)',
    );
  }
}
