part of 'session_edge_cases_test.dart';

void _registerCrossBoundary() {
  group('cross-boundary timing', () {
    test('stop across UTC midnight, month and week boundaries keeps duration',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      h.current = DateTime.utc(2026, 1, 31, 23, 45);
      final monthStart = _session(await h.call('start_session', {
        'description': 'month end',
      }));
      h.current = DateTime.utc(2026, 2, 1, 0, 15);
      final monthStopped = _session(await h.call('stop_session'));
      expect(monthStopped['id'], monthStart['id']);
      expect(monthStopped['startedAt'], '2026-01-31T23:45:00.000Z');
      expect(monthStopped['stoppedAt'], '2026-02-01T00:15:00.000Z');
      expect(monthStopped['durationSeconds'], 1800);

      // 2026-03-01 is a Sunday; the session crosses into Monday.
      h.current = DateTime.utc(2026, 3, 1, 23, 50);
      await h.call('start_session', {'description': 'week end'});
      h.current = DateTime.utc(2026, 3, 2, 0, 10);
      final weekStopped = _session(await h.call('stop_session'));
      expect(weekStopped['startedAt'], '2026-03-01T23:50:00.000Z');
      expect(weekStopped['stoppedAt'], '2026-03-02T00:10:00.000Z');
      expect(weekStopped['durationSeconds'], 1200);

      // Range filters use startedAt, so the session belongs to the week
      // containing its start even though it stopped the next day.
      final weekRange = _sessions(await h.call('list_sessions', {
        'from': '2026-03-01T00:00:00Z',
        'to': '2026-03-02T00:00:00Z',
      }));
      expect(weekRange.map((s) => s['id']), [weekStopped['id']]);

      final previousWeek = _sessions(await h.call('list_sessions', {
        'from': '2026-02-01T00:00:00Z',
        'to': '2026-03-01T00:00:00Z',
      }));
      expect(previousWeek, isEmpty);
    });

    test('fixed offset clock and timestamps normalize to UTC across a day',
        () async {
      final h = _MemoryHarness();
      addTearDown(h.close);

      // 00:30+05:30 is still the previous day in UTC.
      h.current = DateTime.parse('2026-01-01T00:30:00+05:30');
      final started = _session(await h.call('start_session', {
        'description': 'late night',
      }));
      expect(started['startedAt'], '2025-12-31T19:00:00.000Z');
      expect(started['createdAt'], '2025-12-31T19:00:00.000Z');

      h.current = DateTime.parse('2026-01-01T06:00:00+05:30');
      final stopped = _session(await h.call('stop_session'));
      expect(stopped['startedAt'], '2025-12-31T19:00:00.000Z');
      expect(stopped['stoppedAt'], '2026-01-01T00:30:00.000Z');
      expect(stopped['updatedAt'], '2026-01-01T00:30:00.000Z');
      expect(stopped['durationSeconds'], 19800);

      h.current = DateTime.parse('2026-02-01T05:00:00+05:30');
      final second = _session(await h.call('start_session', {
        'startedAt': '2026-02-01T00:15:00+05:30',
      }));
      expect(second['startedAt'], '2026-01-31T18:45:00.000Z');
      expect(second['createdAt'], '2026-01-31T23:30:00.000Z');

      final inRange = _sessions(await h.call('list_sessions', {
        'from': '2026-02-01T00:00:00+05:30',
        'to': '2026-02-01T01:00:00+05:30',
      }));
      expect(inRange.map((s) => s['id']), [second['id']]);
    });
  });
}
