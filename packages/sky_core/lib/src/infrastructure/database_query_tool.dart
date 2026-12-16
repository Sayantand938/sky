import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';

part 'sql_guard.dart';

class DatabaseQueryTools {
  DatabaseQueryTools({
    required this.path,
    this.rowCap = AppConfig.databaseRowCap,
    this.maxCellLength = AppConfig.databaseMaxCellLength,
  })  : assert(rowCap > 0),
        assert(maxCellLength > 0);

  final String path;
  final int rowCap;
  final int maxCellLength;

  List<AssistantTool> get tools => [
        _QueryDataTool(this),
        _DescribeSchemaTool(this),
      ];

  Future<String> _queryData(Map<String, Object?> arguments) async {
    final raw = arguments['sql'];
    if (raw is! String) {
      return jsonEncode({'error': 'Provide a SQL query string.'});
    }
    final check = _validateQuery(raw);
    if (check.error != null) return jsonEncode({'error': check.error});
    if (!File(path).existsSync()) {
      return jsonEncode({'error': 'Database file not found.'});
    }
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      db.execute('PRAGMA query_only = ON');
      final result = db.select(check.sql!);
      final rawRows = result.rows;
      final truncated = rawRows.length > rowCap;
      final rows = <List<Object?>>[];
      final count = rawRows.length < rowCap ? rawRows.length : rowCap;
      for (var i = 0; i < count; i++) {
        rows.add([
          for (final value in rawRows[i]) _encodeCell(value),
        ]);
      }
      return jsonEncode({
        'columns': result.columnNames,
        'rows': rows,
        'rowCount': rows.length,
        'truncated': truncated,
      });
    } on SqliteException catch (error) {
      return jsonEncode({'error': 'SQL error: ${error.message}'});
    } on Object catch (error) {
      return jsonEncode({'error': 'SQL error: $error'});
    } finally {
      db?.close();
    }
  }

  Object? _encodeCell(Object? value) {
    if (value == null) return null;
    if (value is Uint8List) return '<blob ${value.length} bytes>';
    if (value is String) {
      if (value.length > maxCellLength) {
        return '${value.substring(0, maxCellLength)}… [truncated]';
      }
      return value;
    }
    if (value is bool || value is num) return value;
    return value.toString();
  }

  /// Static, startup-time summary of tables and views with column names only.
  String schemaSummary() {
    if (!File(path).existsSync()) return '';
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      db.execute('PRAGMA query_only = ON');
      final objects = db.select(
        "SELECT type, name FROM sqlite_master "
        "WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%' "
        'ORDER BY type, name',
      );
      final tables = <String>[];
      final views = <String>[];
      for (final row in objects) {
        final type = row['type'] as String;
        final name = row['name'] as String;
        if (type == 'table') {
          final quoted = '"${name.replaceAll('"', '""')}"';
          final info = db.select('PRAGMA table_info($quoted)');
          final columns = [
            for (final column in info) column['name'] as String,
          ];
          tables.add('$name(${columns.join(', ')})');
        } else {
          final description = name == 'active_transactions'
              ? ' (transactions where deleted_at IS NULL)'
              : '';
          views.add('$name$description');
        }
      }
      final summary = 'Tables: '
          '${tables.isEmpty ? '(none)' : tables.join('; ')}. '
          'Views: ${views.isEmpty ? '(none)' : views.join('; ')}.';
      if (summary.length <= AppConfig.schemaSummaryMaxChars) return summary;
      return '${summary.substring(0, AppConfig.schemaSummaryMaxChars - 1)}…';
    } on Object {
      return '';
    } finally {
      db?.close();
    }
  }

  Future<String> _describeSchema() async {
    if (!File(path).existsSync()) {
      return jsonEncode({'error': 'Database file not found.'});
    }
    Database? db;
    try {
      db = sqlite3.open(path, mode: OpenMode.readOnly);
      db.execute('PRAGMA query_only = ON');
      final objects = db.select(
        "SELECT type, name, tbl_name, sql FROM sqlite_master "
        "WHERE type IN ('table', 'view', 'index') "
        "AND name NOT LIKE 'sqlite_%' "
        'ORDER BY type, name',
      );
      final tableEntries = <(String, String)>[];
      final indexes = <Map<String, Object?>>[];
      for (final row in objects) {
        final type = row['type'] as String;
        final name = row['name'] as String;
        final tableName = row['tbl_name'] as String;
        final sql = row['sql'];
        if (type == 'index') {
          indexes.add({'name': name, 'table': tableName, 'sql': sql});
        } else {
          tableEntries.add((name, type));
        }
      }
      tableEntries.sort((a, b) => a.$1.compareTo(b.$1));
      final tables = <Map<String, Object?>>[];
      for (final entry in tableEntries) {
        final name = entry.$1;
        final quoted = '"${name.replaceAll('"', '""')}"';
        final info = db.select('PRAGMA table_info($quoted)');
        final columns = <Map<String, Object?>>[];
        for (final column in info) {
          columns.add({
            'name': column['name'] as String,
            'type': column['type'] as String,
            'notNull': ((column['notnull'] as int?) ?? 0) != 0,
            'defaultValue': column['dflt_value'],
            'primaryKey': ((column['pk'] as int?) ?? 0) != 0,
          });
        }
        tables.add({'name': name, 'columns': columns});
      }
      indexes.sort(
        (a, b) => (a['name'] as String).compareTo(b['name'] as String),
      );
      return jsonEncode({'tables': tables, 'indexes': indexes});
    } on SqliteException catch (error) {
      return jsonEncode({'error': 'SQL error: ${error.message}'});
    } on Object catch (error) {
      return jsonEncode({'error': 'SQL error: $error'});
    } finally {
      db?.close();
    }
  }
}
