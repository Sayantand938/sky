import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'package:sky/features/chat/chat_page.dart';
import 'package:sky/theme/app_theme.dart';

import 'helpers/fake_sky_backend.dart';
import 'helpers/fake_sky_engine.dart';

/// BYOK onboarding: with no key configured, a fresh session opens
/// with Sky's hint message instead of a briefing that could never
/// be fetched. The hint is computed by ChatPage from the engine
/// (live + empty key) — the engine is the settings source of truth,
/// so these tests use a live fake engine with default (empty) key.
void main() {
  Future<ChatDriver> pumpChat(
    WidgetTester tester,
    FakeSkyEngine engine, {
    ChatSession? initialSession,
  }) async {
    final driver = ChatDriver(engine, initialSession: initialSession);
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          preset: AppThemePreset.sky,
          onPresetChanged: (_) {},
          engine: engine,
          driver: driver,
        ),
      ),
    );
    await tester.pump(); // post-frame callbacks
    return driver;
  }

  testWidgets('fresh session shows the hint, never calls briefing',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder: () async =>
          throw StateError('briefing must not be called without a key'),
    );
    final engine = _LiveEngine(backend);

    final driver = await pumpChat(tester, engine);
    await tester.pump();

    expect(find.textContaining('mistral api key'), findsOneWidget);
    // The hint is a real sky message in the driver's session.
    expect(driver.session.messages, hasLength(1));
    expect(driver.session.messages.single.author, MessageAuthor.sky);
    expect(
      driver.session.messages.single.text,
      contains('byok'),
    );
  });

  testWidgets('restored session gets no hint', (tester) async {
    final backend = FakeSkyBackend((_) async => 'reply');
    final engine = _LiveEngine(backend);
    final existing = ChatSession.create().copyWith(
      messages: [
        ChatMessage(
          id: 1,
          author: MessageAuthor.me,
          text: 'earlier message',
          sentAt: DateTime.utc(2026, 1, 1),
        ),
      ],
    );

    await pumpChat(tester, engine, initialSession: existing);
    await tester.pump();

    expect(find.textContaining('mistral api key'), findsNothing);
    expect(find.text('earlier message'), findsOneWidget);
  });

  testWidgets('a keyed live engine gets the briefing, not the hint',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder: () async => 'morning briefing',
    );
    final engine = _LiveEngine(
      backend,
      settings: const SkySettings(apiKey: 'real-key'),
    );

    await pumpChat(tester, engine);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('morning briefing'), findsOneWidget);
    expect(find.textContaining('mistral api key'), findsNothing);
  });

  testWidgets('without a live engine the briefing path is unchanged',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder: () async => 'morning briefing',
    );

    await pumpChat(tester, FakeSkyEngine(backend));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('morning briefing'), findsOneWidget);
  });
}

/// A fake engine that claims to be live — exercises the BYOK hint
/// path without real infrastructure.
class _LiveEngine extends FakeSkyEngine {
  _LiveEngine(super._backend, {super.settings});

  @override
  bool get isLive => true;
}
