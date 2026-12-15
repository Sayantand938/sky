part of 'session_repository_test.dart';

void _registerSessionCrud() {
  group('CRUD', () {
    test('insert, find, update and delete a session', () async {
      final start = DateTime.utc(2026, 1, 1, 10);
      final stop = DateTime.utc(2026, 1, 1, 10, 30);
      final active = _session(
        id: 'sess_1',
        startedAt: start,
        description: 'Write tests',
        category: 'work',
        tags: const ['coding', 'dart'],
      );

      await repository.insert(active);

      final loaded = await repository.findById('sess_1');
      expect(loaded, isNotNull);
      expect(loaded!.id, 'sess_1');
      expect(loaded.startedAt, start);
      expect(loaded.startedAt.isUtc, isTrue);
      expect(loaded.stoppedAt, isNull);
      expect(loaded.description, 'Write tests');
      expect(loaded.category, 'work');
      expect(loaded.tags, ['coding', 'dart']);
      expect(loaded.createdAt, start);
      expect(loaded.createdAt.isUtc, isTrue);
      expect(loaded.updatedAt, start);
      expect(await repository.findById('missing'), isNull);

      final updated = loaded.copyWith(
        stoppedAt: stop,
        description: null,
        tags: const ['dart'],
        updatedAt: stop,
      );
      await repository.update(updated);

      final afterUpdate = await repository.findById('sess_1');
      expect(afterUpdate, isNotNull);
      expect(afterUpdate!.stoppedAt, stop);
      expect(afterUpdate.stoppedAt!.isUtc, isTrue);
      expect(afterUpdate.description, isNull);
      expect(afterUpdate.tags, ['dart']);
      expect(afterUpdate.isActive, isFalse);
      expect(afterUpdate.durationSeconds, 1800);
      expect(afterUpdate.updatedAt, stop);

      await repository.delete('sess_1');
      expect(await repository.findById('sess_1'), isNull);
    });
  });

  group('findActive', () {
    test('returns the most recently started active session', () async {
      expect(await repository.findActive(), isNull);

      await repository.insert(_session(
        id: 'old_active',
        startedAt: DateTime.utc(2026, 1, 1, 8),
        tags: const ['old'],
      ));
      await repository.insert(_session(
        id: 'running',
        startedAt: DateTime.utc(2026, 1, 1, 9),
        tags: const ['running'],
      ));
      await repository.insert(_session(
        id: 'stopped_latest',
        startedAt: DateTime.utc(2026, 1, 1, 10),
        stoppedAt: DateTime.utc(2026, 1, 1, 11),
      ));

      final active = await repository.findActive();
      expect(active, isNotNull);
      expect(active!.id, 'running');

      await repository.update(active.copyWith(
        stoppedAt: DateTime.utc(2026, 1, 1, 9, 15),
      ));

      final next = await repository.findActive();
      expect(next, isNotNull);
      expect(next!.id, 'old_active');

      await repository.update(next.copyWith(
        stoppedAt: DateTime.utc(2026, 1, 1, 9, 30),
      ));
      expect(await repository.findActive(), isNull);
    });

    test('breaks startedAt ties by id descending', () async {
      final start = DateTime.utc(2026, 1, 1, 9);
      await repository.insert(_session(id: 'a', startedAt: start));
      await repository.insert(_session(id: 'b', startedAt: start));

      final active = await repository.findActive();
      expect(active!.id, 'b');
    });
  });
}
