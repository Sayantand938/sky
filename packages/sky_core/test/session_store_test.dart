import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late SessionStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('session_store_test');
    store = SessionStore(Directory('${temp.path}/sessions'));
  });

  tearDown(() async => temp.delete(recursive: true));

  ChatMessage msg(int id, String text, [MessageAuthor author = MessageAuthor.me]) =>
      ChatMessage(
        id: id,
        author: author,
        text: text,
        sentAt: DateTime.utc(2026, 12, 23),
      );

  test('missing directory: loadLatest null, loadAll empty', () async {
    expect(await store.loadLatest(), isNull);
    expect(await store.loadAll(), isEmpty);
  });

  test('create + save + loadLatest round-trips messages', () async {
    final session = await store.create();
    final updated = session.copyWith(
      messages: [msg(1, 'hi'), msg(2, 'hello', MessageAuthor.sky)],
      updatedAt: DateTime.utc(2026, 12, 23, 12),
    );
    await store.save(updated);

    final loaded = await store.loadLatest();
    expect(loaded, isNotNull);
    expect(loaded!.id, session.id);
    expect(loaded.messages.map((m) => m.text), ['hi', 'hello']);
    expect(loaded.messages[1].author, MessageAuthor.sky);
  });

  test('loadLatest picks the most recently updated session', () async {
    final a = ChatSession.create(now: DateTime(2026, 12, 23, 9));
    final b = ChatSession.create(now: DateTime(2026, 12, 23, 15));
    await store.save(a.copyWith(updatedAt: DateTime(2026, 12, 23, 9)));
    await store.save(b.copyWith(updatedAt: DateTime(2026, 12, 23, 10)));
    // a is updated later than b — latest must be a, not the newer id.
    await store.save(a.copyWith(updatedAt: DateTime(2026, 12, 23, 18)));

    final latest = await store.loadLatest();
    expect(latest!.id, a.id);
  });

  test('corrupt files are skipped, not fatal', () async {
    final session = await store.create();
    await File(
      '${temp.path}/sessions/broken.json',
    ).writeAsString('{nope');

    final all = await store.loadAll();
    expect(all.length, 1);
    expect(all.first.id, session.id);
  });

  test('one file per session; /new-style rotation keeps the old file', () async {
    final first = await store.create();
    await store.save(
      first.copyWith(messages: [msg(1, 'ping')]),
    );
    // Simulate /new: a fresh session is saved; the old file remains.
    final second = ChatSession.create(
      now: DateTime.now().add(const Duration(seconds: 1)),
    );
    await store.save(second);

    final all = await store.loadAll();
    expect(all.length, 2);
    final old = all.firstWhere((s) => s.id == first.id);
    expect(old.messages.map((m) => m.text), ['ping']);
    final fresh = all.firstWhere((s) => s.id == second.id);
    expect(fresh.messages, isEmpty);
  });

  test('compaction state round-trips and stays lenient when absent',
      () async {
    final session = await store.create();
    final compacted = session.copyWith(
      messages: [msg(1, 'old'), msg(2, 'newer')],
      compactionSummary: 'Summary of old messages',
      compactedUpToIndex: 1,
    );
    await store.save(compacted);

    final loaded = await store.loadLatest();
    expect(loaded!.compactionSummary, 'Summary of old messages');
    expect(loaded.compactedUpToIndex, 1);
    expect(loaded.messages, hasLength(2)); // full history kept

    // Clearing compaction (the /cls path) persists the reset.
    await store.save(compacted.copyWith(clearCompaction: true));
    final cleared = await store.loadLatest();
    expect(cleared!.compactionSummary, isNull);
    expect(cleared.compactedUpToIndex, 0);

    // Old session files without compaction keys still load.
    await File('${temp.path}/sessions/legacy.json').writeAsString(
      '{"id": "legacy", "createdAt": "2026-12-23T00:00:00.000", '
      '"updatedAt": "2026-12-23T00:00:00.000", "messages": []}',
    );
    final legacy = (await store.loadAll()).firstWhere(
      (s) => s.id == 'legacy',
    );
    expect(legacy.compactionSummary, isNull);
    expect(legacy.compactedUpToIndex, 0);
  });
}
