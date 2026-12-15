part of 'session_tools_test.dart';

void _registerSessionQueries() {
  group('list_sessions', () {
    setUp(() async {
      Future<void> add(
        String id,
        DateTime startedAt, {
        DateTime? stoppedAt,
        String category = 'general',
        List<String> tags = const [],
      }) async {
        await repository.insert(Session(
          id: id,
          startedAt: startedAt.toUtc(),
          stoppedAt: stoppedAt?.toUtc(),
          category: category,
          tags: tags,
          createdAt: startedAt.toUtc(),
          updatedAt: (stoppedAt ?? startedAt).toUtc(),
        ));
      }

      await add(
        'a',
        DateTime.utc(2026, 1, 1, 9),
        stoppedAt: DateTime.utc(2026, 1, 1, 9, 30),
        category: 'study',
        tags: ['math'],
      );
      await add(
        'b',
        DateTime.utc(2026, 1, 2, 9),
        stoppedAt: DateTime.utc(2026, 1, 2, 10),
        category: 'work',
        tags: ['math', 'code'],
      );
      await add(
        'c',
        DateTime.utc(2026, 1, 3, 9),
        category: 'study',
        tags: ['code'],
      );
      await add(
        'd',
        DateTime.utc(2026, 1, 4, 9),
        stoppedAt: DateTime.utc(2026, 1, 4, 9, 10),
        category: 'study',
        tags: ['math'],
      );
    });

    test('filters by range, category, tag, activeOnly and limit', () async {
      final all = _sessions(await call('list_sessions'));
      expect(all.map((s) => s['id']), ['d', 'c', 'b', 'a']);

      final range = _sessions(await call('list_sessions', {
        'from': '2026-01-02T00:00:00Z',
        'to': '2026-01-04T00:00:00Z',
      }));
      expect(range.map((s) => s['id']), ['c', 'b']);

      final study = _sessions(await call('list_sessions', {
        'category': ' study ',
      }));
      expect(study.map((s) => s['id']), ['d', 'c', 'a']);

      final math = _sessions(await call('list_sessions', {'tag': ' math '}));
      expect(math.map((s) => s['id']), ['d', 'b', 'a']);

      final active = _sessions(await call('list_sessions', {
        'activeOnly': true,
      }));
      expect(active.map((s) => s['id']), ['c']);

      final limited = _sessions(await call('list_sessions', {'limit': 2}));
      expect(limited.map((s) => s['id']), ['d', 'c']);

      final lowerClamp = _sessions(await call('list_sessions', {'limit': 0}));
      expect(lowerClamp.length, 1);
      final upperClamp =
          _sessions(await call('list_sessions', {'limit': 500}));
      expect(upperClamp.map((s) => s['id']), ['d', 'c', 'b', 'a']);
    });

    test('rejects invalid list arguments', () async {
      final reversed = await call('list_sessions', {
        'from': '2026-01-04T00:00:00Z',
        'to': '2026-01-01T00:00:00Z',
      });
      expect(reversed['error'], isNotEmpty);

      final badLimitString =
          await call('list_sessions', {'limit': '5'});
      expect(badLimitString['error'], isNotEmpty);
      final badLimitDouble = await call('list_sessions', {'limit': 5.5});
      expect(badLimitDouble['error'], isNotEmpty);
      final badActiveOnly =
          await call('list_sessions', {'activeOnly': 'yes'});
      expect(badActiveOnly['error'], isNotEmpty);
      final blankCategory =
          await call('list_sessions', {'category': '  '});
      expect(blankCategory['error'], isNotEmpty);
      final badFrom = await call('list_sessions', {'from': 'nope'});
      expect(badFrom['error'], isNotEmpty);
    });
  });

  test('delete_session deletes an existing session and errors when missing',
      () async {
    final started = _session(await call('start_session'));
    final id = started['id'] as String;
    final deleted = await call('delete_session', {'id': id});
    expect(deleted['deleted'], id);
    expect(deleted['session'], isA<Map>());
    expect(await repository.findById(id), isNull);

    final missing = await call('delete_session', {'id': id});
    expect(missing['error'], contains('not found'));

    final noId = await call('delete_session');
    expect(noId['error'], isNotEmpty);
  });

  test('invalid argument types return error JSON instead of throwing',
      () async {
    final cases = <MapEntry<String, Map<String, Object?>>>[
      MapEntry('start_session', {'tags': 'not-a-list'}),
      MapEntry('start_session', {'tags': [1]}),
      MapEntry('start_session', {'category': 42}),
      MapEntry('start_session', {'description': 7}),
      MapEntry('start_session', {'startedAt': 'not-a-date'}),
      MapEntry('start_session', {'startedAt': 123}),
      MapEntry('stop_session', {'id': 99}),
      MapEntry('update_session', {'id': 99}),
      MapEntry('update_session', {'id': 'x', 'tags': 'nope'}),
      MapEntry('update_session', {'id': 'x', 'startedAt': 'nope'}),
      MapEntry('delete_session', {'id': 99}),
    ];
    for (final entry in cases) {
      final result = await call(entry.key, entry.value);
      expect(
        result['error'],
        isA<String>(),
        reason: '${entry.key} with ${entry.value}',
      );
    }
    // A valid active session is unaffected by the failed updates above.
    final started = _session(await call('start_session'));
    final update = await call('update_session', {
      'id': started['id'],
      'startedAt': 'nope',
    });
    expect(update['error'], isA<String>());
    final stored = await repository.findById(started['id'] as String);
    expect(stored!.startedAt, DateTime.utc(2026, 1, 1, 10));
  });
}
