part of 'session_edge_cases_test.dart';

void _registerPersistence() {
  group('persistence and query tools', () {
    test('file database keeps sessions and active state across reopen',
        () async {
      final dir = await Directory.systemTemp.createTemp('sky_session_persist_');
      final file = File('${dir.path}/sky.sqlite');
      AppDatabase? db;
      try {
        var current = DateTime.utc(2026, 2, 10, 9);
        db = AppDatabase.file(file);
        var repo = DriftSessionRepository(db);
        var tools = _byName(SessionTools(repo, now: () => current).tools);

        final startedA = _session(await _call(tools, 'start_session', {
          'description': 'morning',
          'category': 'work',
          'tags': ['deep', 'focus'],
        }));
        final idA = startedA['id'] as String;
        current = DateTime.utc(2026, 2, 10, 9, 40);
        final stoppedA = _session(await _call(tools, 'stop_session'));
        expect(stoppedA['durationSeconds'], 2400);
        expect(stoppedA['id'], idA);

        current = DateTime.utc(2026, 2, 10, 10);
        final startedB = _session(await _call(tools, 'start_session', {
          'description': 'afternoon',
          'category': 'study',
          'tags': ['reading'],
        }));
        final idB = startedB['id'] as String;
        expect(idA, isNot(idB));

        await db.close();
        db = null;

        db = AppDatabase.file(file);
        repo = DriftSessionRepository(db);
        final reopenedTools =
            _byName(SessionTools(repo, now: () => current).tools);

        final active = await repo.findActive();
        expect(active, isNotNull);
        expect(active!.id, idB);
        expect(active.description, 'afternoon');
        expect(active.category, 'study');
        expect(active.tags, ['reading']);
        expect(active.startedAt, DateTime.utc(2026, 2, 10, 10));
        expect(active.stoppedAt, isNull);

        final storedA = await repo.findById(idA);
        expect(storedA, isNotNull);
        expect(storedA!.description, 'morning');
        expect(storedA.category, 'work');
        expect(storedA.tags, ['deep', 'focus']);
        expect(storedA.startedAt, DateTime.utc(2026, 2, 10, 9));
        expect(storedA.stoppedAt, DateTime.utc(2026, 2, 10, 9, 40));
        expect(storedA.durationSeconds, 2400);

        final listed = await repo.list(const SessionQuery());
        expect(listed.map((s) => s.id), [idB, idA]);
        final listedActive =
            await repo.list(const SessionQuery(activeOnly: true));
        expect(listedActive.map((s) => s.id), [idB]);
        final work = await repo.list(const SessionQuery(category: 'work'));
        expect(work.map((s) => s.id), [idA]);
        final tagged = await repo.list(const SessionQuery(tag: 'reading'));
        expect(tagged.map((s) => s.id), [idB]);
        final toolListed =
            _sessions(await _call(reopenedTools, 'list_sessions'));
        expect(toolListed.map((s) => s['id']), [idB, idA]);

        current = DateTime.utc(2026, 2, 10, 10, 15);
        final stoppedB = _session(await _call(reopenedTools, 'stop_session'));
        expect(stoppedB['id'], idB);
        expect(stoppedB['stoppedAt'], '2026-02-10T10:15:00.000Z');
        expect(stoppedB['durationSeconds'], 900);
        expect(await repo.findActive(), isNull);
        expect(await repo.list(const SessionQuery()), hasLength(2));
      } finally {
        await db?.close();
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      }
    });

    test('query tools describe sessions and aggregate durations with SQL',
        () async {
      final dir = await Directory.systemTemp.createTemp('sky_session_query_');
      final file = File('${dir.path}/sky.sqlite');
      AppDatabase? db;
      try {
        db = AppDatabase.file(file);
        final repo = DriftSessionRepository(db);
        final t0 = DateTime.utc(2026, 1, 31, 23, 30);
        await repo.insert(_storedSession(
          id: 'study_cross_month',
          startedAt: t0,
          stoppedAt: DateTime.utc(2026, 2, 1, 0),
          description: 'month end',
          category: 'study',
          tags: const ['night'],
        ));
        await repo.insert(_storedSession(
          id: 'study_stopped',
          startedAt: DateTime.utc(2026, 2, 1, 9),
          stoppedAt: DateTime.utc(2026, 2, 1, 10),
          category: 'study',
        ));
        await repo.insert(_storedSession(
          id: 'work_stopped',
          startedAt: DateTime.utc(2026, 2, 1, 11),
          stoppedAt: DateTime.utc(2026, 2, 1, 11, 15),
          category: 'work',
        ));
        await repo.insert(_storedSession(
          id: 'study_active',
          startedAt: DateTime.utc(2026, 2, 1, 12),
          category: 'study',
          tags: const ['live'],
        ));

        final queryTools = _byName(DatabaseQueryTools(path: file.path).tools);
        final schema = await _call(queryTools, 'describe_schema');
        expect(schema['error'], isNull);
        final tables = (schema['tables'] as List).cast<Map>();
        final sessionsTable =
            tables.firstWhere((table) => table['name'] == 'sessions');
        final columns = (sessionsTable['columns'] as List).cast<Map>();
        final columnByName = {
          for (final column in columns) column['name'] as String: column,
        };
        expect(
          columnByName.keys,
          containsAll([
            'id',
            'started_at',
            'stopped_at',
            'description',
            'category',
            'tags',
            'created_at',
            'updated_at',
          ]),
        );
        expect(columnByName['id']!['primaryKey'], true);
        expect(columnByName['started_at']!['type'], 'TEXT');
        expect(columnByName['started_at']!['notNull'], true);
        expect(columnByName['stopped_at']!['notNull'], false);
        expect(columnByName['category']!['defaultValue'], "'general'");
        expect(columnByName['tags']!['defaultValue'], "'[]'");

        final indexes = (schema['indexes'] as List).cast<Map>();
        expect(
          indexes.map((index) => index['name']),
          containsAll([
            'sessions_started_at_idx',
            'sessions_category_idx',
            'sessions_active_idx',
          ]),
        );

        final aggregate = await _call(queryTools, 'query_data', {
          'sql': '''
            SELECT
              category,
              CAST(ROUND(SUM(
                COALESCE(
                  julianday(stopped_at),
                  julianday('2026-02-01T12:30:00.000Z')
                ) - julianday(started_at)
              ) * 86400) AS INTEGER) AS total_seconds,
              COUNT(*) AS session_count
            FROM sessions
            GROUP BY category
            ORDER BY category
          ''',
        });
        expect(aggregate['error'], isNull);
        expect(
          aggregate['columns'],
          ['category', 'total_seconds', 'session_count'],
        );
        expect(aggregate['rows'], [
          ['study', 7200, 3],
          ['work', 900, 1],
        ]);

        final before = await _call(queryTools, 'query_data', {
          'sql': 'SELECT id, category, stopped_at FROM sessions ORDER BY id',
        });
        final expectedRows = before['rows'];
        expect(expectedRows, hasLength(4));

        final rejectedSql = <String>[
          'DELETE FROM sessions',
          "UPDATE sessions SET category = 'hacked'",
          "INSERT INTO sessions (id, started_at, category, tags, "
              "created_at, updated_at) VALUES ('x', "
              "'2026-02-01T00:00:00.000Z', 'study', '[]', "
              "'2026-02-01T00:00:00.000Z', '2026-02-01T00:00:00.000Z')",
          'DROP TABLE sessions',
          'SELECT 1; DELETE FROM sessions',
          "SELECT * FROM sessions; UPDATE sessions SET description = 'x'",
          'PRAGMA table_info(sessions)',
        ];
        for (final sql in rejectedSql) {
          final result = await _call(queryTools, 'query_data', {'sql': sql});
          expect(result['error'], isA<String>(), reason: sql);
        }

        final after = await _call(queryTools, 'query_data', {
          'sql': 'SELECT id, category, stopped_at FROM sessions ORDER BY id',
        });
        expect(after['rows'], expectedRows);
        final sessions = await repo.list(const SessionQuery());
        expect(sessions, hasLength(4));
        expect(sessions.map((s) => s.id).toSet(), {
          'study_cross_month',
          'study_stopped',
          'work_stopped',
          'study_active',
        });
      } finally {
        await db?.close();
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      }
    });
  });
}
