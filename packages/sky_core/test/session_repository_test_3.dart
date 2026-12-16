part of 'session_repository_test.dart';

void _registerSessionRules() {
  group('JSON and duration', () {
    test('active session toJson has UTC strings and null duration', () {
      final start = DateTime.utc(2026, 1, 1, 10);
      final session = _session(
        id: 'active',
        startedAt: start,
        description: 'Notes',
        category: 'study',
        tags: const ['alpha', 'beta'],
      );

      final json = session.toJson();
      expect(json['id'], 'active');
      expect(json['startedAt'], '2026-01-01T10:00:00.000Z');
      expect(json['stoppedAt'], isNull);
      expect(json['description'], 'Notes');
      expect(json['category'], 'study');
      expect(json['tags'], ['alpha', 'beta']);
      expect(json['createdAt'], '2026-01-01T10:00:00.000Z');
      expect(json['updatedAt'], '2026-01-01T10:00:00.000Z');
      expect(json['active'], isTrue);
      expect(json['durationSeconds'], isNull);
    });

    test('stopped session toJson includes duration and stoppedAt', () {
      final start = DateTime.utc(2026, 1, 1, 10);
      final stop = DateTime.utc(2026, 1, 1, 10, 1, 30);
      final session = _session(
        id: 'stopped',
        startedAt: start,
        stoppedAt: stop,
      );

      final json = session.toJson();
      expect(json['stoppedAt'], '2026-01-01T10:01:30.000Z');
      expect(json['active'], isFalse);
      expect(json['durationSeconds'], 90);
    });

    test('copyWith can clear nullable fields and keep others', () {
      final start = DateTime.utc(2026, 1, 1, 10);
      final stop = DateTime.utc(2026, 1, 1, 11);
      final base = _session(
        id: 'base',
        startedAt: start,
        stoppedAt: stop,
        description: 'desc',
        tags: const ['a'],
      );

      final same = base.copyWith();
      expect(same.stoppedAt, stop);
      expect(same.description, 'desc');

      final cleared = base.copyWith(stoppedAt: null, description: null);
      expect(cleared.stoppedAt, isNull);
      expect(cleared.isActive, isTrue);
      expect(cleared.description, isNull);
      expect(cleared.tags, ['a']);
      expect(cleared.category, 'general');
    });
  });

  group('SessionRules', () {
    test('normalizes category', () {
      expect(SessionRules.normalizeCategory(null), 'general');
      expect(SessionRules.normalizeCategory('   '), 'general');
      expect(SessionRules.normalizeCategory('  work  '), 'work');
      expect(
        () => SessionRules.normalizeCategory('x'.padRight(41, 'x')),
        throwsA(isA<SessionValidationException>()),
      );
    });

    test('normalizes description', () {
      expect(SessionRules.normalizeDescription(null), isNull);
      expect(SessionRules.normalizeDescription('  '), isNull);
      expect(SessionRules.normalizeDescription('  hello  '), 'hello');
      expect(
        () => SessionRules.normalizeDescription('x'.padRight(2001, 'x')),
        throwsA(isA<SessionValidationException>()),
      );
    });

    test('normalizes tags with trimming and deduplication', () {
      expect(SessionRules.normalizeTags(null), isEmpty);
      expect(SessionRules.normalizeTags([' a ', 'b', 'a', 'b ', 'c']),
          ['a', 'b', 'c']);
      expect(
        () => SessionRules.normalizeTags(['ok', '   ']),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        () => SessionRules.normalizeTags(['x'.padRight(41, 'x')]),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        () => SessionRules.normalizeTags(List.generate(21, (i) => 't$i')),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        () => SessionRules.normalizeTags('not a list'),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        () => SessionRules.normalizeTags([
          1,
        ]),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        SessionRules.normalizeTags(
            List.generate(20, (i) => 't$i') + ['t0']),
        hasLength(20),
      );
    });

    test('parses and formats timestamps as UTC', () {
      final parsed = SessionRules.parseTimestamp(
        '2026-01-01T10:00:00+05:00',
        field: 'startedAt',
      );
      expect(parsed.isUtc, isTrue);
      expect(parsed, DateTime.utc(2026, 1, 1, 5));
      expect(
        SessionRules.formatTimestamp(DateTime.parse('2026-01-01T10:00:00+05:00')),
        '2026-01-01T05:00:00.000Z',
      );
      expect(
        SessionRules.parseTimestamp(DateTime.utc(2026, 2, 3), field: 'to'),
        DateTime.utc(2026, 2, 3),
      );
      expect(
        () => SessionRules.parseTimestamp('nope', field: 'from'),
        throwsA(isA<SessionValidationException>()),
      );
      expect(
        () => SessionRules.parseTimestamp(123, field: 'from'),
        throwsA(isA<SessionValidationException>()),
      );
    });

    test('generates unique session ids', () {
      final now = DateTime.utc(2026, 1, 1, 10);
      final a = SessionRules.generateId(now);
      final b = SessionRules.generateId(now);
      expect(a, matches(RegExp(r'^sess_[0-9a-z]+_[0-9a-f]+$')));
      expect(b, matches(RegExp(r'^sess_[0-9a-z]+_[0-9a-f]+$')));
      expect(a, isNot(b));
    });
  });
}
