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

@DriftDatabase(tables: [Messages])
class AppDatabase extends _$AppDatabase {
  AppDatabase.memory() : super(NativeDatabase.memory());
  AppDatabase.file(File file) : super(NativeDatabase.createInBackground(file));

  static const int currentSchemaVersion = 1;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _createIndexes();
        },
        // Drift does not wrap migrations itself. Without this transaction, a
        // failed step leaves the file half-migrated.
        onUpgrade: (m, from, to) => transaction(() async {
          await _createIndexes();
        }),
      );

  Future<void> _createIndexes() => customStatement(
        'CREATE INDEX IF NOT EXISTS messages_created_at_idx '
        'ON messages (created_at, id)',
      );
}
