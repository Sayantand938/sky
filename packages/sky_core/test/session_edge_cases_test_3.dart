part of 'session_edge_cases_test.dart';

void _registerValidation() {
  group('validation', () {
    test('invalid tags are rejected and duplicates are deduped', () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      final invalidTags = <Object?>[
        'not-a-list',
        [1],
        ['ok', '   '],
        ['x' * 41],
        List.generate(21, (i) => 'tag$i'),
      ];
      for (final tags in invalidTags) {
        final result = await h.call('start_session', {'tags': tags});
        expect(result['error'], isA<String>(), reason: 'tags: $tags');
        expect(await h.repo.findActive(), isNull);
      }

      final twentyOneEntriesWithDuplicate = [
        ...List.generate(20, (i) => 'tag$i'),
        ' tag0 ',
      ];
      final started = _session(await h.call('start_session', {
        'tags': twentyOneEntriesWithDuplicate,
      }));
      expect(started['tags'], List.generate(20, (i) => 'tag$i'));

      h.current = DateTime.utc(2026, 1, 1, 10, 5);
      await h.call('stop_session', {'id': started['id']});

      final deduped = _session(await h.call('update_session', {
        'id': started['id'],
        'tags': [' work ', 'deep', 'work', 'deep'],
      }));
      expect(deduped['tags'], ['work', 'deep']);

      final badUpdate = await h.call('update_session', {
        'id': started['id'],
        'tags': ['ok', '  '],
      });
      expect(badUpdate['error'], isA<String>());
      final tooManyUpdate = await h.call('update_session', {
        'id': started['id'],
        'tags': List.generate(21, (i) => 'unique$i'),
      });
      expect(tooManyUpdate['error'], isA<String>());

      final stored = await h.repo.findById(started['id'] as String);
      expect(stored!.tags, ['work', 'deep']);
    });

    test('invalid timestamps and list arguments return error JSON', () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      final badTimestamps = <Object?>[
        'not-a-date',
        '',
        '   ',
        '2026-99-99',
        '2026-02-30',
        '2026-01-01T25:00:00Z',
        '2026-01-01T10:00:00+25:00',
        123,
        true,
      ];
      for (final value in badTimestamps) {
        final result = await h.call('start_session', {'startedAt': value});
        expect(result['error'], isA<String>(), reason: 'startedAt: $value');
      }
      expect(await h.repo.findActive(), isNull);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final started = _session(await h.call('start_session'));
      final id = started['id'] as String;

      for (final arguments in <Map<String, Object?>>[
        {'id': id, 'startedAt': 'nope'},
        {'id': id, 'stoppedAt': 'not-a-date'},
        {'id': id, 'startedAt': 42},
        {'id': id, 'stoppedAt': true},
      ]) {
        final result = await h.call('update_session', arguments);
        expect(result['error'], isA<String>(), reason: '$arguments');
      }
      final stored = await h.repo.findById(id);
      expect(stored!.startedAt, DateTime.utc(2026, 1, 1, 10));
      expect(stored.stoppedAt, isNull);

      for (final arguments in <Map<String, Object?>>[
        {'from': 'nope'},
        {'to': 123},
        {'from': '2026-01-02T00:00:00Z', 'to': '2026-01-01T00:00:00Z'},
        {'category': 42},
        {'category': ''},
        {'category': 'x' * 41},
        {'tag': 42},
        {'tag': ''},
        {'tag': 'x' * 41},
        {'activeOnly': 'yes'},
        {'limit': '5'},
        {'limit': 5.5},
        {'limit': true},
      ]) {
        final result = await h.call('list_sessions', arguments);
        expect(result['error'], isA<String>(), reason: '$arguments');
      }

      final equalRange = _sessions(await h.call('list_sessions', {
        'from': '2026-01-01T10:00:00Z',
        'to': '2026-01-01T10:00:00Z',
      }));
      expect(equalRange, isEmpty);
    });

    test('list_sessions clamps limits and orders ties by id descending',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      final base = DateTime.utc(2026, 1, 1, 9);
      for (final id in ['a', 'z', 'm']) {
        await h.repo.insert(_storedSession(id: id, startedAt: base));
      }

      final tied = _sessions(await h.call('list_sessions'));
      expect(tied.map((s) => s['id']), ['z', 'm', 'a']);

      final zero = _sessions(await h.call('list_sessions', {'limit': 0}));
      expect(zero.map((s) => s['id']), ['z']);
      final negative =
          _sessions(await h.call('list_sessions', {'limit': -10}));
      expect(negative.map((s) => s['id']), ['z']);

      for (var i = 0; i < 105; i++) {
        await h.repo.insert(_storedSession(
          id: 'bulk_${i.toString().padLeft(3, '0')}',
          startedAt: base.add(Duration(minutes: i + 1)),
        ));
      }

      final capped = _sessions(await h.call('list_sessions', {'limit': 500}));
      expect(capped, hasLength(100));
      expect(capped.first['id'], 'bulk_104');
      expect(capped.last['id'], 'bulk_005');

      final atLimit =
          _sessions(await h.call('list_sessions', {'limit': 100}));
      expect(atLimit, hasLength(100));
      expect(atLimit.first['id'], 'bulk_104');

      // Repository-level limits still default/clamp independently.
      final repoZero = await h.repo.list(const SessionQuery(limit: 0));
      expect(repoZero, hasLength(50));
      final repoNegative = await h.repo.list(const SessionQuery(limit: -5));
      expect(repoNegative, hasLength(50));
      final repoHuge = await h.repo.list(const SessionQuery(limit: 500));
      expect(repoHuge, hasLength(100));
    });

    test('tag filter is exact/case-sensitive and activeOnly excludes stopped',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final first = _session(await h.call('start_session', {
        'category': 'work',
        'tags': ['Work', 'dart'],
      }));
      h.current = DateTime.utc(2026, 1, 1, 10, 10);
      await h.call('stop_session', {'id': first['id']});

      h.current = DateTime.utc(2026, 1, 1, 10, 20);
      final second = _session(await h.call('start_session', {
        'category': 'work',
        'tags': ['work'],
      }));
      h.current = DateTime.utc(2026, 1, 1, 10, 30);
      await h.call('stop_session', {'id': second['id']});

      h.current = DateTime.utc(2026, 1, 1, 10, 40);
      final third = _session(await h.call('start_session', {
        'category': 'study',
        'tags': ['work', 'dart'],
      }));

      final lower = _sessions(await h.call('list_sessions', {'tag': 'work'}));
      expect(lower.map((s) => s['id']), [third['id'], second['id']]);
      final trimmed = _sessions(
          await h.call('list_sessions', {'tag': '  work  '}));
      expect(trimmed.map((s) => s['id']), [third['id'], second['id']]);
      final upper = _sessions(await h.call('list_sessions', {'tag': 'Work'}));
      expect(upper.map((s) => s['id']), [first['id']]);
      final upperAllCaps =
          _sessions(await h.call('list_sessions', {'tag': 'WORK'}));
      expect(upperAllCaps, isEmpty);

      final active =
          _sessions(await h.call('list_sessions', {'activeOnly': true}));
      expect(active.map((s) => s['id']), [third['id']]);
      final activeWork = _sessions(await h.call('list_sessions', {
        'activeOnly': true,
        'category': 'work',
      }));
      expect(activeWork, isEmpty);
      final activeStudy = _sessions(await h.call('list_sessions', {
        'activeOnly': true,
        'category': 'study',
      }));
      expect(activeStudy.map((s) => s['id']), [third['id']]);

      h.current = DateTime.utc(2026, 1, 1, 11);
      await h.call('stop_session', {'id': third['id']});
      final noneActive =
          _sessions(await h.call('list_sessions', {'activeOnly': true}));
      expect(noneActive, isEmpty);
    });

    test('delete_session removes from list and frees the active slot',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final first = _session(await h.call('start_session'));
      final firstId = first['id'] as String;
      final deleted = await h.call('delete_session', {'id': firstId});
      expect(deleted['deleted'], firstId);
      expect(deleted['session'], isA<Map>());
      expect(_sessions(await h.call('list_sessions')), isEmpty);
      expect(await h.repo.findActive(), isNull);

      h.current = DateTime.utc(2026, 1, 1, 10, 5);
      final second = _session(await h.call('start_session'));
      final secondId = second['id'] as String;
      expect(
        _sessions(await h.call('list_sessions')).map((s) => s['id']),
        [secondId],
      );

      final missing = await h.call('delete_session', {'id': firstId});
      expect(missing['error'], contains('not found'));
      expect(
        _sessions(await h.call('list_sessions')).map((s) => s['id']),
        [secondId],
      );

      await h.call('delete_session', {'id': secondId});
      expect(_sessions(await h.call('list_sessions')), isEmpty);
      h.current = DateTime.utc(2026, 1, 1, 10, 10);
      final third = await h.call('start_session');
      expect(third['error'], isNull);
    });

    test('a second active session is rejected until the first is stopped',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final first = _session(await h.call('start_session'));
      final second = await h.call('start_session');
      expect(
        second['error'],
        'An active session already exists (id ${first['id']}). '
        'Stop it before starting another.',
      );
      expect(await h.repo.list(const SessionQuery()), hasLength(1));

      h.current = DateTime.utc(2026, 1, 1, 10, 5);
      await h.call('stop_session', {'id': first['id']});
      final third = _session(await h.call('start_session'));
      expect(third['id'], isNot(first['id']));
      expect(await h.repo.list(const SessionQuery()), hasLength(2));
      final active =
          _sessions(await h.call('list_sessions', {'activeOnly': true}));
      expect(active.map((s) => s['id']), [third['id']]);
    });

    test('tool schemas expose the expected property shapes', () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      final list = h.sessionTools.tools;
      expect(list.map((t) => t.name).toList(), ['timer']);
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
      expect((props['description'] as Map)['type'], ['string', 'null']);
      expect((props['stoppedAt'] as Map)['type'], ['string', 'null']);
      expect((props['tags'] as Map)['type'], 'array');
      expect((props['activeOnly'] as Map)['type'], 'boolean');
      expect((props['limit'] as Map)['type'], 'integer');
    });
  });
}
