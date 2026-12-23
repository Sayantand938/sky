import 'dart:async';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

/// ChatDriver — the single source of truth for conversation state:
/// sync user-message append, serialized reply flow, epoch guard
/// against stale replies, briefing and direct sky messages.
void main() {
  late FakeEngine engine;
  late ChatDriver driver;

  setUp(() {
    engine = FakeEngine();
    driver = ChatDriver(engine, now: () => DateTime.utc(2026, 1, 1, 12));
  });

  test('send appends user + sky messages and persists both states', () async {
    engine.reply = 'hi there';
    final appended = await driver.send('hello');

    expect(appended.map((m) => m.text), ['hi there']);
    expect(appended.single.author, MessageAuthor.sky);
    final messages = driver.session.messages;
    expect(messages.length, 2);
    expect(messages[0].author, MessageAuthor.me);
    expect(messages[0].text, 'hello');
    expect(messages[1].id, 2);
    // Persisted after the user message AND after the reply.
    expect(engine.savedSessions.length, 2);
    expect(engine.savedSessions.last.messages.length, 2);
  });

  test('the user message is appended synchronously', () async {
    engine.reply = 'ok';
    final pending = driver.send('hello');
    // Before any await resolves, the session already shows the message.
    expect(driver.session.messages.map((m) => m.text), ['hello']);
    await pending;
  });

  test('multi-part replies become one sky message per part', () async {
    engine.reply = 'first|||second|||third';
    final appended = await driver.send('hi');
    expect(appended.map((m) => m.text), ['first', 'second', 'third']);
    expect(driver.session.messages.length, 4);
  });

  test('report markers split onto their own bubble without |||', () async {
    engine.reply = 'Done.\n\n[[report:dec.html]]';
    final appended = await driver.send('report');
    expect(appended.map((m) => m.text), [
      'Done.',
      '[[report:dec.html]]',
    ]);
  });

  test('compaction fires over the trigger: summary + tail sent', () async {
    driver = ChatDriver(
      engine,
      triggerTokens: 10,
      tailTokens: 5,
      now: () => DateTime.utc(2026, 1, 1, 12),
    );
    engine.reply = 'ok';
    await driver.send('a' * 200);
    await driver.send('b' * 200);

    expect(engine.summarizeCalls, 1);
    expect(driver.session.compactionSummary, 'fake summary');
    expect(driver.session.compactedUpToIndex, greaterThan(0));
    expect(engine.lastEarlierSummary, 'fake summary');
    expect(
      engine.lastHistory.length,
      lessThan(driver.session.messages.length),
    );
  });

  test('no compaction under the trigger', () async {
    engine.reply = 'ok';
    await driver.send('short');
    expect(engine.summarizeCalls, 0);
    expect(driver.session.compactionSummary, isNull);
    expect(engine.lastEarlierSummary, isNull);
  });

  test('a reply failure still persists the user message', () async {
    engine.failure = const ChatNetworkFailure('boom');
    await expectLater(driver.send('hello'), throwsA(isA<ChatFailure>()));
    expect(engine.savedSessions.length, 1);
    expect(engine.savedSessions.single.messages.length, 1);
    expect(engine.savedSessions.single.messages.single.text, 'hello');
  });

  test('concurrent sends serialize the reply flow', () async {
    final completer = Completer<String>();
    engine.reply = 'r2';
    engine.replyCompleter = completer; // one-shot: first reply waits
    final first = driver.send('one');
    final second = driver.send('two');
    // Both user messages appended synchronously, in call order.
    expect(driver.session.messages.map((m) => m.text), ['one', 'two']);
    // The second reply flow must not start while the first waits.
    await Future<void>.delayed(Duration.zero);
    expect(engine.replyCalls, 1);
    completer.complete('r1');
    await first;
    await second;
    expect(engine.replyCalls, 2);
    expect(
      driver.session.messages.map((m) => m.text),
      ['one', 'two', 'r1', 'r2'],
    );
  });

  test('clear during flight discards the stale reply', () async {
    final completer = Completer<String>();
    engine.replyCompleter = completer;
    final pending = driver.send('hello');
    await Future<void>.delayed(Duration.zero);
    // clear() mutates the session synchronously; its persist queues
    // behind the in-flight flow, so don't await it yet.
    final cleared = driver.clear();
    expect(driver.session.messages, isEmpty);
    completer.complete('late reply');
    final appended = await pending;
    expect(appended, isEmpty);
    await cleared;
    expect(driver.session.messages, isEmpty);
  });

  test('newSession during flight discards the stale reply', () async {
    final completer = Completer<String>();
    engine.replyCompleter = completer;
    final pending = driver.send('hello');
    await Future<void>.delayed(Duration.zero);
    final rotated = driver.newSession();
    completer.complete('late reply');
    final appended = await pending;
    expect(appended, isEmpty);
    await rotated;
    expect(driver.session.messages, isEmpty);
  });

  test('newSession rotates to a fresh persisted session', () async {
    engine.reply = 'ok';
    await driver.send('hello');
    final oldId = driver.session.id;

    await driver.newSession();
    expect(driver.session.id, isNot(oldId));
    expect(driver.session.messages, isEmpty);
    expect(engine.savedSessions.last.messages, isEmpty);
  });

  test('clear empties messages and compaction, keeps the session', () async {
    driver = ChatDriver(
      engine,
      triggerTokens: 10,
      tailTokens: 5,
      now: () => DateTime.utc(2026, 1, 1, 12),
    );
    engine.reply = 'ok';
    await driver.send('a' * 200);
    await driver.send('b' * 200);
    final id = driver.session.id;
    expect(driver.session.compactionSummary, isNotNull);

    await driver.clear();
    expect(driver.session.id, id);
    expect(driver.session.messages, isEmpty);
    expect(driver.session.compactionSummary, isNull);
    expect(driver.session.compactedUpToIndex, 0);
  });

  test('load picks up the latest persisted session', () async {
    final existing = ChatSession.create(now: DateTime.utc(2026, 1, 1)).copyWith(
      messages: [
        ChatMessage(
          id: 1,
          author: MessageAuthor.me,
          text: 'earlier',
          sentAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
    engine.latest = existing;
    await driver.load();
    expect(driver.session.id, existing.id);
    expect(driver.session.messages.single.text, 'earlier');

    engine.reply = 'ok';
    await driver.send('next');
    expect(driver.session.messages.last.id, 3);
  });

  test('initialSession seeds the driver state', () async {
    final existing = ChatSession.create(now: DateTime.utc(2026, 1, 1)).copyWith(
      messages: [
        ChatMessage(
          id: 7,
          author: MessageAuthor.me,
          text: 'seeded',
          sentAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );
    driver = ChatDriver(
      engine,
      initialSession: existing,
      now: () => DateTime.utc(2026, 1, 1, 12),
    );
    expect(driver.session.id, existing.id);
    engine.reply = 'ok';
    await driver.send('next');
    // Ids continue after the seeded max.
    expect(driver.session.messages.last.id, 9);
  });

  test('addSkyMessage appends synchronously and persists', () async {
    final pending = driver.addSkyMessage('paste your key');
    expect(driver.session.messages.single.text, 'paste your key');
    expect(driver.session.messages.single.author, MessageAuthor.sky);
    await pending;
    expect(engine.savedSessions.last.messages.length, 1);
  });

  test('fetchBriefing appends and returns the message', () async {
    engine.briefingText = 'you have 2 open tasks';
    final message = await driver.fetchBriefing();
    expect(message?.text, 'you have 2 open tasks');
    expect(driver.session.messages.single.text, 'you have 2 open tasks');
    expect(engine.savedSessions.last.messages.length, 1);
  });

  test('fetchBriefing returns null on an empty briefing', () async {
    engine.briefingText = '   ';
    expect(await driver.fetchBriefing(), isNull);
    expect(driver.session.messages, isEmpty);
  });

  test('fetchBriefing propagates ChatFailure', () async {
    engine.briefingFailure = const ChatNetworkFailure('offline');
    await expectLater(
      driver.fetchBriefing(),
      throwsA(isA<ChatNetworkFailure>()),
    );
  });

  test('fetchBriefing goes stale when the session is cleared', () async {
    final completer = Completer<String>();
    engine.briefingCompleter = completer;
    final pending = driver.fetchBriefing();
    await Future<void>.delayed(Duration.zero);
    await driver.clear();
    completer.complete('late briefing');
    expect(await pending, isNull);
    expect(driver.session.messages, isEmpty);
  });
}

/// Minimal in-memory SkyEngine fake for driver tests.
class FakeEngine implements SkyEngine {
  String reply = 'ok';
  Completer<String>? replyCompleter;
  var replyCalls = 0;
  ChatFailure? failure;
  String briefingText = '';
  Completer<String>? briefingCompleter;
  ChatFailure? briefingFailure;
  ChatSession? latest;
  final savedSessions = <ChatSession>[];
  var summarizeCalls = 0;
  String? lastEarlierSummary;
  List<ChatMessage> lastHistory = [];

  @override
  bool get isLive => false;

  @override
  SkySettings get settings => SkySettings.defaults;

  @override
  Future<void> saveSettings(SkySettings settings) async {}

  @override
  Future<ChatSession> loadSession() async =>
      latest ?? ChatSession.create();

  @override
  Future<void> saveSession(ChatSession session) async {
    savedSessions.add(session);
    latest = session;
  }

  @override
  Future<ChatSession> createSession() async => ChatSession.create();

  @override
  Future<String?> readReport(String fileName) async => null;

  @override
  Future<String?> openReport(String fileName) async => null;

  @override
  Future<void> seedMemory() async {}

  @override
  Future<String> exportData() async => '{}';

  @override
  Future<int> importData(String archiveJson) async => 0;

  @override
  Future<String> replyTo(
    List<ChatMessage> history, {
    String? earlierSummary,
  }) async {
    final failure = this.failure;
    if (failure != null) throw failure;
    replyCalls++;
    lastHistory = history;
    lastEarlierSummary = earlierSummary;
    // One-shot: only the first caller waits on the completer.
    final completer = replyCompleter;
    replyCompleter = null;
    if (completer != null) return completer.future;
    return reply;
  }

  @override
  Future<String> summarizeHistory(
    List<ChatMessage> messages, {
    String? previousSummary,
  }) async {
    summarizeCalls++;
    return 'fake summary';
  }

  @override
  Future<String> briefing() async {
    final failure = briefingFailure;
    if (failure != null) throw failure;
    final completer = briefingCompleter;
    if (completer != null) return completer.future;
    return briefingText;
  }
}
