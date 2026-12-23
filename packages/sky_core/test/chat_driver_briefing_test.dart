import 'dart:async';

import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

/// ChatDriver — the single source of truth for conversation state:
/// sync user-message append, serialized reply flow, epoch guard
/// against stale replies, briefing and direct sky messages.
import 'helpers/fake_engine.dart';

void main() {
  late FakeEngine engine;
  late ChatDriver driver;

  setUp(() {
    engine = FakeEngine();
    driver = ChatDriver(engine, now: () => DateTime.utc(2026, 1, 1, 12));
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
