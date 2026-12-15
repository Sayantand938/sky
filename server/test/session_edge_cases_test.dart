import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:test/test.dart';

part 'session_edge_cases_test_1.dart';
part 'session_edge_cases_test_2.dart';
part 'session_edge_cases_test_3.dart';
part 'session_edge_cases_test_4.dart';

Map<String, Object?> _decode(String raw) =>
    jsonDecode(raw) as Map<String, Object?>;

Map<String, Object?> _session(Map<String, Object?> result) =>
    (result['session'] as Map).cast<String, Object?>();

List<Map<String, Object?>> _sessions(Map<String, Object?> result) =>
    (result['sessions'] as List)
        .map((entry) => (entry as Map).cast<String, Object?>())
        .toList();

Map<String, AssistantTool> _byName(List<AssistantTool> tools) => {
      for (final tool in tools) tool.name: tool,
    };

const _legacyOps = {
  'start_session': 'start',
  'stop_session': 'stop',
  'update_session': 'update',
  'list_sessions': 'list',
  'delete_session': 'delete',
};

Future<Map<String, Object?>> _call(
  Map<String, AssistantTool> tools,
  String name, [
  Map<String, Object?> arguments = const {},
]) async {
  final op = _legacyOps[name];
  if (op != null) {
    return _decode(
      await tools['timer']!.call({'op': op, ...arguments}),
    );
  }
  return _decode(await tools[name]!.call(arguments));
}

class _MemoryHarness {
  _MemoryHarness() {
    db = AppDatabase.memory();
    repo = DriftSessionRepository(db);
    current = DateTime.utc(2026, 1, 1, 10);
    sessionTools = SessionTools(repo, now: () => current);
    tools = _byName(sessionTools.tools);
  }

  late final AppDatabase db;
  late final DriftSessionRepository repo;
  late DateTime current;
  late final SessionTools sessionTools;
  late final Map<String, AssistantTool> tools;

  Future<Map<String, Object?>> call(
    String name, [
    Map<String, Object?> arguments = const {},
  ]) =>
      _call(tools, name, arguments);

  Future<void> close() => db.close();
}

Session _storedSession({
  required String id,
  required DateTime startedAt,
  DateTime? stoppedAt,
  String? description,
  String category = 'general',
  List<String> tags = const [],
}) =>
    Session(
      id: id,
      startedAt: startedAt.toUtc(),
      stoppedAt: stoppedAt?.toUtc(),
      description: description,
      category: category,
      tags: tags,
      createdAt: startedAt.toUtc(),
      updatedAt: (stoppedAt ?? startedAt).toUtc(),
    );

void main() {
  _registerCrossBoundary();
  _registerDurations();
  _registerValidation();
  _registerPersistence();
}
