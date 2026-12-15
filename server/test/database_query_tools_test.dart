import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late File dbFile;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sky_database_tools_test_');
    dbFile = File('${tempDir.path}/test.sqlite');
    final db = sqlite3.open(dbFile.path);
    db.execute(
      'CREATE TABLE items ('
      'id INTEGER PRIMARY KEY, '
      'name TEXT NOT NULL, '
      'note TEXT DEFAULT \'n/a\')',
    );
    db.execute(
      'CREATE INDEX idx_items_name ON items(name)',
    );
    db.execute(
        "INSERT INTO items (id, name, note) VALUES (1, 'alpha', 'first')");
    db.execute(
        "INSERT INTO items (id, name, note) VALUES (2, 'beta', 'second')");
    db.execute(
      "INSERT INTO items (id, name, note) VALUES (3, 'gamma', 'a very long note value')",
    );
    db.execute('CREATE TABLE blobs (id INTEGER PRIMARY KEY, data BLOB)');
    db.execute(
      'INSERT INTO blobs (id, data) VALUES (1, ?)',
      [
        Uint8List.fromList([1, 2, 3, 4])
      ],
    );
    db.close();
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  AssistantTool toolNamed(DatabaseQueryTools tools, String name) =>
      tools.tools.firstWhere((tool) => tool.name == name);

  Future<Map<String, Object?>> call(
    AssistantTool tool, [
    Map<String, Object?> arguments = const {},
  ]) async {
    return jsonDecode(await tool.call(arguments)) as Map<String, Object?>;
  }

  test('exposes query_data and describe_schema tools', () {
    final tools = DatabaseQueryTools(path: dbFile.path);
    expect(
      tools.tools.map((tool) => tool.name),
      ['query_data', 'describe_schema'],
    );
    final queryTool = toolNamed(tools, 'query_data');
    expect(queryTool.parameters['required'], contains('sql'));
    expect(queryTool.description.toLowerCase(), contains('read-only'));
    expect(queryTool.description, contains('SELECT'));
    expect(queryTool.description, contains('WITH'));
    final schemaTool = toolNamed(tools, 'describe_schema');
    expect(schemaTool.parameters['properties'], isEmpty);
  });

  test('describe_schema lists tables, columns and indexes', () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(toolNamed(tools, 'describe_schema'));
    final tables = result['tables'] as List;
    expect(tables.map((table) => (table as Map)['name']), ['blobs', 'items']);

    final items = tables.cast<Map>().firstWhere(
          (table) => table['name'] == 'items',
        );
    final columns = (items['columns'] as List).cast<Map>();
    expect(columns.map((column) => column['name']), ['id', 'name', 'note']);
    final id = columns.first;
    expect(id['type'], 'INTEGER');
    expect(id['notNull'], isFalse);
    expect(id['primaryKey'], isTrue);
    final name = columns[1];
    expect(name['type'], 'TEXT');
    expect(name['notNull'], isTrue);
    expect(name['defaultValue'], isNull);
    final note = columns[2];
    expect(note['defaultValue'], "'n/a'");
    expect(note['primaryKey'], isFalse);

    final indexes = (result['indexes'] as List).cast<Map>();
    expect(indexes, hasLength(1));
    expect(indexes.single['name'], 'idx_items_name');
    expect(indexes.single['table'], 'items');
    expect(indexes.single['sql'], contains('CREATE INDEX'));
  });

  test('query_data runs a simple SELECT and returns columns and rows',
      () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT id, name, note FROM items ORDER BY id'},
    );
    expect(result['columns'], ['id', 'name', 'note']);
    expect(result['rows'], [
      [1, 'alpha', 'first'],
      [2, 'beta', 'second'],
      [3, 'gamma', 'a very long note value'],
    ]);
    expect(result['rowCount'], 3);
    expect(result['truncated'], isFalse);
  });

  test('query_data accepts WITH queries and trailing semicolons', () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {
        'sql': 'WITH picked AS (SELECT name FROM items WHERE id = 2) '
            'SELECT name FROM picked;',
      },
    );
    expect(result['columns'], ['name']);
    expect(result['rows'], [
      ['beta'],
    ]);
    expect(result['rowCount'], 1);
    expect(result['truncated'], isFalse);
  });

  test('query_data accepts leading comments and semicolons inside strings',
      () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {
        'sql': '-- leading comment\n/* another */ '
            "SELECT 'a;b' AS value, 1 AS \"x;y\";",
      },
    );
    expect(result['columns'], ['value', 'x;y']);
    expect(result['rows'], [
      ['a;b', 1],
    ]);
  });

  test('query_data truncates rows at rowCap', () async {
    final tools = DatabaseQueryTools(path: dbFile.path, rowCap: 2);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT id FROM items ORDER BY id'},
    );
    expect(result['rows'], [
      [1],
      [2],
    ]);
    expect(result['rowCount'], 2);
    expect(result['truncated'], isTrue);
  });

  test('query_data truncates long string cells and encodes blobs', () async {
    final tools = DatabaseQueryTools(path: dbFile.path, maxCellLength: 5);
    final long = await call(
      toolNamed(tools, 'query_data'),
      {'sql': "SELECT note FROM items WHERE id = 3"},
    );
    final cell = ((long['rows'] as List).single as List).single as String;
    expect(cell, 'a ver… [truncated]');

    final blob = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT data FROM blobs WHERE id = 1'},
    );
    expect(blob['rows'], [
      ['<blob 4 bytes>'],
    ]);
  });

  test('query_data rejects multiple statements', () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT 1; SELECT 2'},
    );
    expect(result['error'], isA<String>());
  });

  for (final sql in [
    'DELETE FROM items',
    'UPDATE items SET name = \'x\'',
    'DROP TABLE items',
    'PRAGMA table_info(items)',
    "ATTACH DATABASE 'other.sqlite' AS other",
    'INSERT INTO items (id, name) VALUES (9, \'x\')',
    'WITH x AS (SELECT 1) DELETE FROM items',
    '',
    '   ',
    '-- only a comment',
  ]) {
    test('query_data rejects dangerous or empty SQL: $sql', () async {
      final tools = DatabaseQueryTools(path: dbFile.path);
      final result = await call(
        toolNamed(tools, 'query_data'),
        {'sql': sql},
      );
      expect(result['error'], isA<String>());
    });
  }

  test('rejected DELETE leaves the database unchanged', () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final rejected = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'DELETE FROM items;'},
    );
    expect(rejected['error'], isA<String>());
    final count = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT COUNT(*) AS count FROM items'},
    );
    expect(count['rows'], [
      [3],
    ]);
    final db = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select('SELECT COUNT(*) AS count FROM items');
      expect(rows.single['count'], 3);
    } finally {
      db.close();
    }
  });

  test('query_data returns an error for SQL syntax errors', () async {
    final tools = DatabaseQueryTools(path: dbFile.path);
    final result = await call(
      toolNamed(tools, 'query_data'),
      {'sql': 'SELECT * FROM does_not_exist'},
    );
    expect(result['error'], isA<String>());
    expect(result['error'] as String, startsWith('SQL error:'));
  });

  test('missing sql and missing database produce error JSON', () async {
    final missing = DatabaseQueryTools(path: '${tempDir.path}/missing.sqlite');
    final missingQuery = await call(
      toolNamed(missing, 'query_data'),
      {'sql': 'SELECT 1'},
    );
    expect(missingQuery['error'], isA<String>());
    final missingSchema = await call(toolNamed(missing, 'describe_schema'));
    expect(missingSchema['error'], isA<String>());

    final tools = DatabaseQueryTools(path: dbFile.path);
    final noSql = await call(toolNamed(tools, 'query_data'));
    expect(noSql['error'], isA<String>());
  });
}
