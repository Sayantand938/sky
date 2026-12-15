part of 'session_edge_cases_test.dart';

void _registerDurations() {
  group('durations and state validation', () {
    test('zero duration is allowed while negative stop/update are rejected',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final started = _session(await h.call('start_session'));
      final id = started['id'] as String;

      h.current = DateTime.utc(2026, 1, 1, 9, 59, 59);
      final earlyById = await h.call('stop_session', {'id': id});
      expect(earlyById['error'], 'stop time is before start time');
      final earlyActive = await h.call('stop_session');
      expect(earlyActive['error'], 'stop time is before start time');
      final stillActive = await h.repo.findById(id);
      expect(stillActive!.isActive, isTrue);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final zero = _session(await h.call('stop_session'));
      expect(zero['durationSeconds'], 0);
      expect(zero['active'], false);
      expect(await h.repo.findActive(), isNull);

      final badStop = await h.call('update_session', {
        'id': id,
        'stoppedAt': '2026-01-01T09:59:00Z',
      });
      expect(badStop['error'], 'stop time is before start time');
      final badStart = await h.call('update_session', {
        'id': id,
        'startedAt': '2026-01-01T10:01:00Z',
      });
      expect(badStart['error'], 'stop time is before start time');

      final persisted = await h.repo.findById(id);
      expect(persisted!.startedAt, DateTime.utc(2026, 1, 1, 10));
      expect(persisted.stoppedAt, DateTime.utc(2026, 1, 1, 10));

      h.current = DateTime.utc(2026, 1, 1, 12);
      final future = _session(await h.call('start_session', {
        'startedAt': '2026-01-01T13:00:00Z',
      }));
      expect(future['startedAt'], '2026-01-01T13:00:00.000Z');
      final futureStop = await h.call('stop_session');
      expect(futureStop['error'], 'stop time is before start time');
    });

    test('reopening with stoppedAt null restores active state and stops again',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final started = _session(await h.call('start_session'));
      final id = started['id'] as String;

      h.current = DateTime.utc(2026, 1, 1, 10, 10);
      final stopped = _session(await h.call('stop_session', {'id': id}));
      expect(stopped['durationSeconds'], 600);

      h.current = DateTime.utc(2026, 1, 1, 10, 20);
      final reopened = _session(await h.call('update_session', {
        'id': id,
        'stoppedAt': null,
      }));
      expect(reopened['stoppedAt'], isNull);
      expect(reopened['active'], true);
      expect(reopened['durationSeconds'], isNull);
      expect(reopened['updatedAt'], '2026-01-01T10:20:00.000Z');
      expect((await h.repo.findActive())!.id, id);

      h.current = DateTime.utc(2026, 1, 1, 10, 30);
      final stoppedAgain = _session(await h.call('stop_session', {'id': id}));
      expect(stoppedAgain['stoppedAt'], '2026-01-01T10:30:00.000Z');
      expect(stoppedAgain['durationSeconds'], 1800);
      expect(await h.repo.findActive(), isNull);
    });

    test('update_session preserves omitted fields and clears nullable ones',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 1, 10);
      final started = _session(await h.call('start_session', {
        'description': '  Keep me  ',
        'category': 'work',
        'tags': ['a', 'b'],
      }));
      final id = started['id'] as String;

      h.current = DateTime.utc(2026, 1, 1, 10, 5);
      await h.call('stop_session', {'id': id});

      h.current = DateTime.utc(2026, 1, 1, 10, 10);
      final categoryOnly = _session(await h.call('update_session', {
        'id': id,
        'category': 'study',
      }));
      expect(categoryOnly['description'], 'Keep me');
      expect(categoryOnly['tags'], ['a', 'b']);
      expect(categoryOnly['category'], 'study');
      expect(categoryOnly['startedAt'], '2026-01-01T10:00:00.000Z');
      expect(categoryOnly['stoppedAt'], '2026-01-01T10:05:00.000Z');
      expect(categoryOnly['active'], false);
      expect(categoryOnly['updatedAt'], '2026-01-01T10:10:00.000Z');

      h.current = DateTime.utc(2026, 1, 1, 10, 20);
      final cleared = _session(await h.call('update_session', {
        'id': id,
        'description': null,
        'category': '   ',
        'tags': null,
      }));
      expect(cleared['description'], isNull);
      expect(cleared['category'], 'general');
      expect(cleared['tags'], isEmpty);
      expect(cleared['stoppedAt'], '2026-01-01T10:05:00.000Z');
      expect(cleared['active'], false);

      h.current = DateTime.utc(2026, 1, 1, 10, 30);
      final noop = _session(await h.call('update_session', {'id': id}));
      expect(noop['description'], isNull);
      expect(noop['category'], 'general');
      expect(noop['tags'], isEmpty);
      expect(noop['startedAt'], '2026-01-01T10:00:00.000Z');
      expect(noop['stoppedAt'], '2026-01-01T10:05:00.000Z');
      expect(noop['updatedAt'], '2026-01-01T10:30:00.000Z');

      final retagged = _session(await h.call('update_session', {
        'id': id,
        'tags': ['x', 'y'],
      }));
      expect(retagged['tags'], ['x', 'y']);
      final tagsCleared = _session(await h.call('update_session', {
        'id': id,
        'tags': [],
      }));
      expect(tagsCleared['tags'], isEmpty);
    });
  });
}
