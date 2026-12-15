import 'dart:io';

import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('sky_schema_sum_'));
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('renders tables and known view with column names only', () {
    final file = File('${dir.path}/sky.sqlite');
    final db = sqlite3.open(file.path);
    try {
      db.execute(
        'CREATE TABLE transactions (id TEXT PRIMARY KEY, '
        'amount_minor INTEGER, deleted_at TEXT)',
      );
      db.execute('CREATE VIEW active_transactions AS '
          'SELECT id, amount_minor FROM transactions WHERE deleted_at IS NULL');
      db.execute('CREATE TABLE sessions (id TEXT, started_at TEXT)');
    } finally {
      db.close();
    }
    final summary = DatabaseQueryTools(path: file.path).schemaSummary();
    expect(summary, contains('Tables:'));
    expect(summary, contains('sessions(id, started_at)'));
    expect(summary, contains('transactions(id, amount_minor, deleted_at)'));
    expect(
      summary,
      contains('active_transactions (transactions where deleted_at IS NULL)'),
    );
    expect(summary.indexOf('sessions'), lessThan(summary.indexOf('transactions')));
  });

  test('empty database and missing file produce safe summaries', () {
    final empty = File('${dir.path}/empty.sqlite');
    final db = sqlite3.open(empty.path);
    db.close();
    final summary = DatabaseQueryTools(path: empty.path).schemaSummary();
    expect(summary, contains('Tables: (none)'));
    expect(summary, contains('Views: (none)'));
    expect(
      DatabaseQueryTools(path: '${dir.path}/missing.sqlite').schemaSummary(),
      isEmpty,
    );
  });

  test('caps the summary at 1500 characters with an ellipsis', () {
    final file = File('${dir.path}/big.sqlite');
    final db = sqlite3.open(file.path);
    try {
      for (var i = 0; i < 60; i++) {
        final columns = [
          for (var c = 0; c < 8; c++) 'column_${c}_${'x' * 5} TEXT',
        ].join(', ');
        db.execute('CREATE TABLE table_$i ($columns)');
      }
    } finally {
      db.close();
    }
    final summary = DatabaseQueryTools(path: file.path).schemaSummary();
    expect(summary.length, lessThanOrEqualTo(1500));
    expect(summary, endsWith('…'));
  });
}
