import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  ChatMessage msg(int id, String text) => ChatMessage(
    id: id,
    author: MessageAuthor.me,
    text: text,
    sentAt: DateTime.utc(2026, 12, 23),
  );

  group('estimation', () {
    test('text tokens are chars / 4, rounded up', () {
      expect(estimateTextTokens(''), 0);
      expect(estimateTextTokens('abcd'), 1);
      expect(estimateTextTokens('abcde'), 2);
      expect(estimateTextTokens('x' * 400), 100);
    });

    test('message tokens include per-message overhead', () {
      expect(estimateMessageTokens(msg(1, 'x' * 400)), 100 + 8);
    });

    test('history tokens skip the compacted prefix', () {
      final messages = [
        msg(1, 'x' * 400), // 108 tokens
        msg(2, 'y' * 400), // 108 tokens
        msg(3, 'z' * 400), // 108 tokens
      ];
      expect(estimateHistoryTokens(messages), 324);
      expect(estimateHistoryTokens(messages, fromIndex: 1), 216);
      expect(estimateHistoryTokens(messages, fromIndex: 99), 0);
    });
  });

  group('planCompaction', () {
    test('returns null under the trigger', () {
      final messages = [msg(1, 'short'), msg(2, 'also short')];
      expect(
        planCompaction(messages, compactedUpToIndex: 0),
        isNull,
      );
    });

    test('returns null with fewer than two uncompacted messages', () {
      final messages = [msg(1, 'x' * 100000)];
      expect(
        planCompaction(
          messages,
          compactedUpToIndex: 0,
          triggerTokens: 10,
        ),
        isNull,
      );
    });

    test('folds the oldest messages, keeps a verbatim tail', () {
      // 10 messages of 400 chars = 108 tokens each = 1080 total.
      final messages = [
        for (var i = 1; i <= 10; i++) msg(i, 'x' * 400),
      ];
      final plan = planCompaction(
        messages,
        compactedUpToIndex: 0,
        triggerTokens: 500,
        tailTokens: 250,
      )!;
      // Tail budget 250 tokens fits 2 messages (216), not 3 (324).
      expect(plan.splitIndex, 8);
      expect(plan.toSummarize.map((m) => m.id), [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(plan.tail.map((m) => m.id), [9, 10]);
    });

    test('always keeps the newest message, even when huge', () {
      final messages = [
        msg(1, 'a' * 400),
        msg(2, 'b' * 400),
        msg(3, 'c' * 100000), // far over any tail budget
      ];
      final plan = planCompaction(
        messages,
        compactedUpToIndex: 0,
        triggerTokens: 100,
        tailTokens: 50,
      )!;
      expect(plan.tail.map((m) => m.id), [3]);
      expect(plan.toSummarize.map((m) => m.id), [1, 2]);
    });

    test('only the uncompacted suffix counts toward the trigger', () {
      final messages = [
        for (var i = 1; i <= 10; i++) msg(i, 'x' * 400),
      ];
      // Prefix already compacted: remaining 2 messages = 216 tokens.
      expect(
        planCompaction(
          messages,
          compactedUpToIndex: 8,
          triggerTokens: 500,
        ),
        isNull,
      );
      // But with a low trigger the suffix compacts from index 8.
      final plan = planCompaction(
        messages,
        compactedUpToIndex: 8,
        triggerTokens: 100,
        tailTokens: 50,
      )!;
      expect(plan.splitIndex, 9);
      expect(plan.toSummarize.map((m) => m.id), [9]);
      expect(plan.tail.map((m) => m.id), [10]);
    });

    test('clamps a stale compactedUpToIndex', () {
      final messages = [msg(1, 'x' * 400), msg(2, 'y' * 400)];
      expect(
        planCompaction(
          messages,
          compactedUpToIndex: 99,
          triggerTokens: 1,
        ),
        isNull,
      );
    });

    test('hard ceiling halves the tail budget', () {
      final messages = [
        for (var i = 1; i <= 10; i++) msg(i, 'x' * 400),
      ];
      final normal = planCompaction(
        messages,
        compactedUpToIndex: 0,
        triggerTokens: 100,
        tailTokens: 400,
        hardCeilingTokens: 100000,
      )!;
      final aggressive = planCompaction(
        messages,
        compactedUpToIndex: 0,
        triggerTokens: 100,
        tailTokens: 400,
        hardCeilingTokens: 500, // total 1080 > ceiling
      )!;
      // Normal: 400-token tail fits 3 messages (324).
      expect(normal.tail, hasLength(3));
      // Aggressive: 200-token tail fits 1 message (108).
      expect(aggressive.tail, hasLength(1));
      expect(aggressive.tail.single.id, 10);
    });
  });
}
