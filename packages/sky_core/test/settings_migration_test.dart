import 'dart:io';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

void main() {
  test('upgrades a v4 database file and adds persisted settings', () async {
    final dir = await Directory.systemTemp.createTemp('sky_settings_migration_');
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
        raw.execute('''
          CREATE TABLE pending_actions (
            id TEXT NOT NULL PRIMARY KEY,
            reply_message_id TEXT NOT NULL,
            tool TEXT NOT NULL,
            arguments_json TEXT NOT NULL,
            summary TEXT NOT NULL,
            status TEXT NOT NULL,
            result_json TEXT NULL,
            created_at TEXT NOT NULL,
            expires_at TEXT NOT NULL,
            resolved_at TEXT NULL
          )
        ''');
        raw.execute(
          "INSERT INTO messages (id, role, body, created_at) "
          "VALUES ('m1', 'user', 'hello', '2026-01-01T00:00:00.000Z')",
        );
        raw.execute('PRAGMA user_version = 4');
      } finally {
        raw.close();
      }

      appDb = AppDatabase.file(file);
      final version = await appDb
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.data.values.first, AppDatabase.currentSchemaVersion);
      expect(version.data.values.first, 5);

      final messages = await appDb.select(appDb.messages).get();
      expect(messages, hasLength(1));
      expect(messages.single.body, 'hello');

      final repo = DriftSettingsRepository(appDb);
      expect(await repo.read(SettingsService.themeKey), isNull);
      await repo.write(SettingsService.themeKey, ThemePreference.dark.name);
      expect(await repo.read(SettingsService.themeKey), 'dark');
      expect((await SettingsService(repo).load()).theme, ThemePreference.dark);
    } finally {
      await appDb?.close();
      await dir.delete(recursive: true);
    }
  });
}
