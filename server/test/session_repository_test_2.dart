part of 'session_repository_test.dart';

void _registerSessionList() {
  group('list', () {
    test('orders by startedAt DESC then id DESC', () async {
      final t1 = DateTime.utc(2026, 1, 1, 8);
      final t2 = DateTime.utc(2026, 1, 1, 9);
      await repository.insert(_session(id: 'a', startedAt: t1));
      await repository.insert(_session(id: 'b', startedAt: t2));
      await repository.insert(_session(id: 'c', startedAt: t2));

      final sessions = await repository.list(const SessionQuery());
      expect(sessions.map((s) => s.id).toList(), ['c', 'b', 'a']);
    });

    test('filters from inclusively and to exclusively', () async {
      final t0 = DateTime.utc(2026, 1, 1, 8);
      final t1 = DateTime.utc(2026, 1, 1, 9);
      final t2 = DateTime.utc(2026, 1, 1, 10);
      await repository.insert(_session(id: 'before', startedAt: t0));
      await repository.insert(_session(id: 'at_from', startedAt: t1));
      await repository.insert(_session(id: 'at_to', startedAt: t2));

      final sessions = await repository.list(SessionQuery(
        from: t1,
        to: t2,
      ));
      expect(sessions.map((s) => s.id).toList(), ['at_from']);

      final inclusiveFrom =
          await repository.list(SessionQuery(from: t1));
      expect(inclusiveFrom.map((s) => s.id).toList(), ['at_to', 'at_from']);

      final exclusiveTo = await repository.list(SessionQuery(to: t2));
      expect(exclusiveTo.map((s) => s.id).toList(), ['at_from', 'before']);
    });

    test('filters by category and activeOnly', () async {
      final t = DateTime.utc(2026, 1, 1, 9);
      await repository.insert(_session(
        id: 'work_active',
        startedAt: t,
        category: 'work',
      ));
      await repository.insert(_session(
        id: 'work_stopped',
        startedAt: t.add(const Duration(minutes: 1)),
        stoppedAt: t.add(const Duration(minutes: 2)),
        category: 'work',
      ));
      await repository.insert(_session(
        id: 'study_work_active',
        startedAt: t.add(const Duration(minutes: 3)),
        category: 'study',
      ));

      final workOnly = await repository.list(
        const SessionQuery(category: 'work'),
      );
      expect(workOnly.map((s) => s.id).toList(), ['work_stopped', 'work_active']);

      final activeOnly = await repository.list(
        const SessionQuery(activeOnly: true),
      );
      expect(activeOnly.map((s) => s.id).toList(),
          ['study_work_active', 'work_active']);

      final combined = await repository.list(
        const SessionQuery(category: 'work', activeOnly: true),
      );
      expect(combined.map((s) => s.id).toList(), ['work_active']);
    });

    test('filters by normalized tag, then applies limit', () async {
      final t = DateTime.utc(2026, 1, 1, 9);
      await repository.insert(_session(
        id: 'one',
        startedAt: t.add(const Duration(minutes: 1)),
        tags: const ['Work', 'dart'],
      ));
      await repository.insert(_session(
        id: 'two',
        startedAt: t.add(const Duration(minutes: 2)),
        tags: const ['work'],
      ));
      await repository.insert(_session(
        id: 'three',
        startedAt: t.add(const Duration(minutes: 3)),
        tags: const ['work', 'dart'],
      ));
      await repository.insert(_session(
        id: 'four',
        startedAt: t.add(const Duration(minutes: 4)),
        tags: const ['other'],
      ));

      final matching = await repository.list(const SessionQuery(tag: 'work'));
      expect(matching.map((s) => s.id).toList(), ['three', 'two']);

      final trimmed =
          await repository.list(const SessionQuery(tag: '  work  '));
      expect(trimmed.map((s) => s.id).toList(), ['three', 'two']);

      final limited = await repository.list(
        const SessionQuery(tag: 'work', limit: 1),
      );
      expect(limited.map((s) => s.id).toList(), ['three']);

      final blankTag = await repository.list(const SessionQuery(tag: '   '));
      expect(blankTag, isEmpty);
    });

    test('applies default and clamped limits', () async {
      final t = DateTime.utc(2026, 1, 1, 9);
      await repository.insert(_session(id: 'a', startedAt: t));
      await repository.insert(_session(id: 'b', startedAt: t.add(const Duration(minutes: 1))));
      await repository.insert(_session(id: 'c', startedAt: t.add(const Duration(minutes: 2))));

      final limited = await repository.list(const SessionQuery(limit: 2));
      expect(limited.map((s) => s.id).toList(), ['c', 'b']);

      final zeroLimit = await repository.list(const SessionQuery(limit: 0));
      expect(zeroLimit.map((s) => s.id).toList(), ['c', 'b', 'a']);

      final negativeLimit =
          await repository.list(const SessionQuery(limit: -5));
      expect(negativeLimit.map((s) => s.id).toList(), ['c', 'b', 'a']);

      final hugeLimit =
          await repository.list(const SessionQuery(limit: 1000));
      expect(hugeLimit.map((s) => s.id).toList(), ['c', 'b', 'a']);
    });
  });
}
