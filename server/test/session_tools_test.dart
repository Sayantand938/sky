import 'dart:convert';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/domain/repositories.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:test/test.dart';

part 'session_tools_test_part.dart';

Map<String, Object?> _decode(String raw) =>
    jsonDecode(raw) as Map<String, Object?>;

Map<String, Object?> _session(Map<String, Object?> result) =>
    (result['session'] as Map).cast<String, Object?>();

List<Map<String, Object?>> _sessions(Map<String, Object?> result) =>
    (result['sessions'] as List)
        .map((entry) => (entry as Map).cast<String, Object?>())
        .toList();

late AppDatabase db;
late SessionRepository repository;
late DateTime current;
late Map<String, AssistantTool> tools;

SessionTools build() {
  final sessionTools = SessionTools(repository, now: () => current);
  return sessionTools;
}

Map<String, AssistantTool> byName(List<AssistantTool> list) => {
      for (final tool in list) tool.name: tool,
    };

const legacyOps = {
  'start_session': 'start',
  'stop_session': 'stop',
  'update_session': 'update',
  'list_sessions': 'list',
  'delete_session': 'delete',
};

Future<Map<String, Object?>> call(
  String name, [
  Map<String, Object?> arguments = const {},
]) async {
  final op = legacyOps[name];
  final raw = op == null
      ? await tools[name]!.call(arguments)
      : await tools['timer']!.call({'op': op, ...arguments});
  return _decode(raw);
}

void main() {
  setUp(() {
    db = AppDatabase.memory();
    repository = DriftSessionRepository(db);
    current = DateTime.utc(2026, 1, 1, 10);
    tools = byName(build().tools);
  });

  tearDown(() async {
    await db.close();
  });
  test('exposes the consolidated timer tool schema', () {
    final list = build().tools;
    expect(list.map((tool) => tool.name), ['timer']);
    final tool = list.single;
    expect(tool.description, isNotEmpty);
    expect(tool.parameters['type'], 'object');
    expect(tool.parameters['additionalProperties'], false);
    expect(tool.parameters['required'], ['op']);
    final props =
        (tool.parameters['properties'] as Map).cast<String, Object?>();
    expect(
      (props['op'] as Map)['enum'],
      ['start', 'stop', 'update', 'list', 'delete'],
    );
    expect(
      props.keys,
      containsAll([
        'op',
        'id',
        'description',
        'category',
        'tags',
        'startedAt',
        'stoppedAt',
        'from',
        'to',
        'tag',
        'activeOnly',
        'limit',
      ]),
    );
    expect((props['tags'] as Map)['type'], 'array');
    expect((props['startedAt'] as Map)['type'], 'string');
  });

  test('start_session defaults use the injected clock', () async {
    final result = await call('start_session');
    expect(result['error'], isNull);
    final session = _session(result);
    expect(session['id'], startsWith('sess_'));
    expect(session['category'], 'general');
    expect(session['tags'], isEmpty);
    expect(session['description'], isNull);
    expect(session['stoppedAt'], isNull);
    expect(session['active'], true);
    expect(session['startedAt'], '2026-01-01T10:00:00.000Z');
    expect(session['createdAt'], '2026-01-01T10:00:00.000Z');
    expect(session['updatedAt'], '2026-01-01T10:00:00.000Z');
    expect(session['durationSeconds'], isNull);

    final active = await repository.findActive();
    expect(active, isNotNull);
    expect(active!.id, session['id']);
  });

  test('start_session accepts custom category, tags, description, startedAt',
      () async {
    final result = await call('start_session', {
      'description': '  Review chapter 4  ',
      'category': ' Study ',
      'tags': [' cs ', 'exam', 'cs'],
      'startedAt': '2026-01-01T09:30:00+01:00',
    });
    expect(result['error'], isNull);
    final session = _session(result);
    expect(session['description'], 'Review chapter 4');
    expect(session['category'], 'Study');
    expect(session['tags'], ['cs', 'exam']);
    expect(session['startedAt'], '2026-01-01T08:30:00.000Z');
    expect(session['createdAt'], '2026-01-01T10:00:00.000Z');
    expect(session['updatedAt'], '2026-01-01T10:00:00.000Z');
  });

  test('start_session rejects a second active session', () async {
    final first = _session(await call('start_session'));
    final second = await call('start_session');
    expect(
      second['error'],
      'An active session already exists (id ${first['id']}). '
      'Stop it before starting another.',
    );
    await call('stop_session');
    final third = await call('start_session');
    expect(third['error'], isNull);
  });

  test('stop_session without id stops the active session', () async {
    final started = _session(await call('start_session'));
    current = DateTime.utc(2026, 1, 1, 10, 30);
    final stopped = await call('stop_session');
    expect(stopped['error'], isNull);
    final session = _session(stopped);
    expect(session['id'], started['id']);
    expect(session['stoppedAt'], '2026-01-01T10:30:00.000Z');
    expect(session['updatedAt'], '2026-01-01T10:30:00.000Z');
    expect(session['active'], false);
    expect(session['durationSeconds'], 1800);
    expect(await repository.findActive(), isNull);
  });

  test('stop_session can stop by id and validates state and time', () async {
    final started = _session(await call('start_session'));
    final id = started['id'] as String;
    current = DateTime.utc(2026, 1, 1, 9, 59);
    final early = await call('stop_session', {'id': id});
    expect(early['error'], 'stop time is before start time');

    current = DateTime.utc(2026, 1, 1, 10, 15);
    final stopped = await call('stop_session', {'id': id});
    expect(_session(stopped)['stoppedAt'], '2026-01-01T10:15:00.000Z');

    final again = await call('stop_session', {'id': id});
    expect(again['error'], isNotEmpty);

    final missing = await call('stop_session', {'id': 'sess_missing'});
    expect(missing['error'], contains('not found'));

    final none = await call('stop_session');
    expect(none['error'], isNotEmpty);
  });

  test('update_session clears description and changes category and tags',
      () async {
    final started = _session(await call('start_session', {
      'description': 'Original',
      'tags': ['one'],
    }));
    final id = started['id'] as String;
    current = DateTime.utc(2026, 1, 1, 10, 20);
    final cleared = _session(await call('update_session', {
      'id': id,
      'description': '   ',
      'category': 'work',
      'tags': ['two', 'three', 'two'],
    }));
    expect(cleared['description'], isNull);
    expect(cleared['category'], 'work');
    expect(cleared['tags'], ['two', 'three']);
    expect(cleared['updatedAt'], '2026-01-01T10:20:00.000Z');
    expect(cleared['startedAt'], started['startedAt']);
  });

  test('update_session validates timestamps and supports reopening', () async {
    final started = _session(await call('start_session'));
    final id = started['id'] as String;
    current = DateTime.utc(2026, 1, 1, 11);
    await call('stop_session', {'id': id});

    final invalid = await call('update_session', {
      'id': id,
      'startedAt': '2026-01-01T12:00:00Z',
    });
    expect(invalid['error'], 'stop time is before start time');
    final persisted = await repository.findById(id);
    expect(persisted!.startedAt, DateTime.utc(2026, 1, 1, 10));

    final moved = await call('update_session', {
      'id': id,
      'startedAt': '2026-01-01T10:05:00Z',
      'stoppedAt': '2026-01-01T10:15:00Z',
    });
    expect(_session(moved)['startedAt'], '2026-01-01T10:05:00.000Z');
    expect(_session(moved)['stoppedAt'], '2026-01-01T10:15:00.000Z');

    final reopened = await call('update_session', {
      'id': id,
      'stoppedAt': null,
    });
    expect(_session(reopened)['stoppedAt'], isNull);
    expect(_session(reopened)['active'], true);
    expect((await repository.findActive())!.id, id);

    final missing = await call('update_session', {'id': 'sess_missing'});
    expect(missing['error'], contains('not found'));
    final noId = await call('update_session', {'category': 'x'});
    expect(noId['error'], isNotEmpty);
  });
  _registerSessionQueries();
}
