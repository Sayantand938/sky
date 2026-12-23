import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky/features/chat/chat_page.dart';
import 'package:sky/theme/app_theme.dart';
import 'package:sky_core/sky_core.dart';

import 'helpers/fake_sky_backend.dart';

/// BYOK onboarding: with no key configured, a fresh session opens
/// with Sky's hint message instead of a briefing that could never
/// be fetched. The app shell only passes the hint on the real-
/// backend path — these tests pump ChatPage directly.
void main() {
  const hint = 'hey — paste your mistral key in settings (byok).';

  Future<void> pumpChat(
    WidgetTester tester,
    FakeSkyBackend backend, {
    String? byokHint,
    List<ChatMessage> initialMessages = const [],
    void Function(List<ChatMessage>)? onMessagesChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          preset: AppThemePreset.sky,
          onPresetChanged: (_) {},
          backend: backend,
          settings: SkySettings.defaults,
          onSettingsSaved: (_) {},
          initialMessages: initialMessages,
          onMessagesChanged: onMessagesChanged ?? (_) {},
          onNewSession: () {},
          byokHint: byokHint,
        ),
      ),
    );
    await tester.pump(); // post-frame callbacks
  }

  testWidgets('fresh session shows the hint, never calls briefing',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder: () async =>
          throw StateError('briefing must not be called without a key'),
    );
    List<ChatMessage>? reported;

    await pumpChat(
      tester,
      backend,
      byokHint: hint,
      onMessagesChanged: (m) => reported = m,
    );

    expect(find.text(hint), findsOneWidget);
    expect(reported, isNotNull);
    expect(reported!.length, 1);
    expect(reported!.first.author, MessageAuthor.sky);
    expect(reported!.first.text, hint);
  });

  testWidgets('restored session gets no hint', (tester) async {
    final backend = FakeSkyBackend((_) async => 'reply');
    final existing = ChatMessage(
      id: 1,
      author: MessageAuthor.me,
      text: 'earlier message',
      sentAt: DateTime.utc(2026, 1, 1),
    );

    await pumpChat(
      tester,
      backend,
      byokHint: hint,
      initialMessages: [existing],
    );

    expect(find.text(hint), findsNothing);
    expect(find.text('earlier message'), findsOneWidget);
  });

  testWidgets('without a hint the briefing path is unchanged',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder: () async => 'morning briefing',
    );

    await pumpChat(tester, backend);
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('morning briefing'), findsOneWidget);
  });
}
