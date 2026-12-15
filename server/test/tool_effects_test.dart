import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';
import 'package:test/test.dart';

void main() {
  late AppDatabase db;
  late Directory docs;
  late List<AssistantTool> tools;

  setUpAll(() async {
    db = AppDatabase.memory();
    docs = Directory.systemTemp.createTempSync('sky_tool_effects_');
    final dbFile = File('${docs.path}/db.sqlite')..writeAsBytesSync([]);
    tools = [
      ...FinanceTools(DriftTransactionRepository(db)).tools,
      ...SessionTools(DriftSessionRepository(db)).tools,
      ...DocumentTools(root: docs.path).tools,
      ...DatabaseQueryTools(path: dbFile.path).tools,
    ];
  });

  tearDownAll(() async {
    await db.close();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  test('effectOf classifies every op', () {
    final finance = tools.firstWhere((t) => t.name == 'finance') as OperationTool;
    final timer = tools.firstWhere((t) => t.name == 'timer') as OperationTool;
    final documents = tools.firstWhere((t) => t.name == 'documents') as OperationTool;
    for (final op in ['record_expense', 'record_income', 'update', 'restore']) {
      expect(finance.effectOf({'op': op}), ToolEffect.write, reason: op);
    }
    expect(finance.effectOf({'op': 'delete'}), ToolEffect.destructive);
    for (final op in ['list', 'balance', 'summarize', 'unknown']) {
      expect(finance.effectOf({'op': op}), ToolEffect.read, reason: op);
    }
    for (final op in ['start', 'stop', 'update']) {
      expect(timer.effectOf({'op': op}), ToolEffect.write, reason: op);
    }
    expect(timer.effectOf({'op': 'delete'}), ToolEffect.destructive);
    expect(timer.effectOf({'op': 'list'}), ToolEffect.read);
    for (final op in ['list', 'search', 'read', 'bogus']) {
      expect(documents.effectOf({'op': op}), ToolEffect.read, reason: op);
    }
    // Non-OperationTools are treated as read by the runner.
    for (final name in ['query_data', 'describe_schema']) {
      expect(tools.firstWhere((t) => t.name == name) is OperationTool, isFalse);
    }
  });

  test('unknown op returns a helpful error for each consolidated tool',
      () async {
    for (final name in ['finance', 'timer', 'documents']) {
      final tool = tools.firstWhere((t) => t.name == name);
      final result = jsonDecode(await tool.call({'op': 'nope'})) as Map;
      expect(result['error'], contains('Unknown op nope'), reason: name);
      expect(result['error'], contains('valid ops:'), reason: name);
    }
  });

  test('all five tool schemas together stay under 6000 characters', () {
    expect(tools.map((t) => t.name).toList(), [
      'finance',
      'timer',
      'documents',
      'query_data',
      'describe_schema',
    ]);
    for (final tool in tools) {
      expect(tool.description, isNotEmpty, reason: tool.name);
      expect(tool.parameters['type'], 'object', reason: tool.name);
      expect(tool.parameters['additionalProperties'], false, reason: tool.name);
      expect(tool.parameters['properties'], isA<Map>(), reason: tool.name);
      expect(tool.parameters['required'], isA<List>(), reason: tool.name);
    }
    final schemas = [
      for (final tool in tools)
        {
          'type': 'function',
          'function': {
            'name': tool.name,
            'description': tool.description,
            'parameters': tool.parameters,
          },
        },
    ];
    final size = jsonEncode(schemas).length;
    expect(size, lessThan(6000), reason: 'schema json length $size');
  });
}
