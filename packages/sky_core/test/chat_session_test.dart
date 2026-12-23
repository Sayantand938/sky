import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  test('create makes a sortable timestamp id', () {
    final s = ChatSession.create(
      now: DateTime(2026, 12, 23, 15, 30, 42, 123),
    );
    expect(s.id, 'session-20261223-153042-123');
    expect(s.messages, isEmpty);
    expect(s.createdAt, s.updatedAt);
  });

  test('ids sort chronologically', () {
    final a = ChatSession.create(now: DateTime(2026, 12, 23, 9));
    final b = ChatSession.create(now: DateTime(2026, 12, 23, 15));
    expect(a.id.compareTo(b.id), lessThan(0));
  });

  test('copyWith updates messages and updatedAt, keeps id', () {
    final s = ChatSession.create(now: DateTime(2026, 12, 23));
    final msg = ChatMessage(
      id: 1,
      author: MessageAuthor.me,
      text: 'hi',
      sentAt: DateTime(2026, 12, 23),
    );
    final c = s.copyWith(
      messages: [msg],
      updatedAt: DateTime(2026, 12, 24),
    );
    expect(c.id, s.id);
    expect(c.createdAt, s.createdAt);
    expect(c.messages.length, 1);
    expect(c.updatedAt, DateTime(2026, 12, 24));
    expect(s.messages, isEmpty); // original untouched
  });

  test('message json round-trip preserves every field', () {
    final m = ChatMessage(
      id: 7,
      author: MessageAuthor.sky,
      text: 'hey there',
      sentAt: DateTime.utc(2026, 12, 23, 10, 30),
    );
    final parsed = ChatMessage.fromJson(
      Map<String, dynamic>.from(m.toJson()),
    );
    expect(parsed, isNotNull);
    expect(parsed!.id, 7);
    expect(parsed.author, MessageAuthor.sky);
    expect(parsed.text, 'hey there');
    expect(parsed.sentAt, m.sentAt);
  });

  test('message fromJson rejects bad shapes', () {
    expect(ChatMessage.fromJson({'id': 'x'}), isNull);
    expect(
      ChatMessage.fromJson({
        'id': 1,
        'author': 'nobody',
        'text': 'hi',
        'sentAt': '2026-12-23T10:00:00.000',
      }),
      isNull,
    );
  });
}
