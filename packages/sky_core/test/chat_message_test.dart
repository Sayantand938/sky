import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  test('copyWith updates fields immutably', () {
    final original = ChatMessage(
      id: 1,
      author: MessageAuthor.me,
      text: 'ping',
      sentAt: DateTime.utc(2026, 12, 22, 10),
    );

    final updated = original.copyWith(
      text: 'pong',
      author: MessageAuthor.sky,
    );

    expect(updated.text, 'pong');
    expect(updated.author, MessageAuthor.sky);
    expect(updated.id, 1);
    expect(updated.sentAt, original.sentAt);

    // Original untouched (AGENTS.md rule 4).
    expect(original.text, 'ping');
    expect(original.author, MessageAuthor.me);
  });
}
