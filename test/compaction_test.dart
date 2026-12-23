import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'package:sky/features/chat/chat_page.dart';
import 'package:sky/theme/app_theme.dart';

import 'helpers/fake_sky_backend.dart';

/// Memory compaction at the UI layer: with a tiny injectable
/// trigger, sending a few messages must fold the oldest into a
/// running summary and send only the verbatim tail plus the
/// summary — while the full history stays on screen.
void main() {
  Future<void> pumpChat(
    WidgetTester tester,
    FakeSkyBackend backend, {
    void Function(String?, int)? onCompaction,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          preset: AppThemePreset.sky,
          onPresetChanged: (_) {},
          backend: backend,
          settings: SkySettings.defaults,
          onSettingsSaved: (_) {},
          onMessagesChanged: (_) {},
          onNewSession: () {},
          onCompactionChanged: onCompaction,
          // Tiny budgets so compaction fires within a test.
          compactionTriggerTokens: 30,
          compactionTailTokens: 20,
        ),
      ),
    );
    await tester.pump(); // briefing post-frame callback
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  testWidgets('old messages fold into a summary; tail stays verbatim',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      summarizer: (_) async => 'SUMMARY',
    );
    final compactionEvents = <(String?, int)>[];
    await pumpChat(
      tester,
      backend,
      onCompaction: (s, i) => compactionEvents.add((s, i)),
    );

    // 40-char message = 10 + 8 overhead = 18 tokens; 'reply' = 10.
    await send(tester, 'a' * 40); // [m1] = 18 <= 30: no compaction
    expect(backend.summarizationCalls, isEmpty);

    await send(tester, 'b' * 40); // [m1, r1, m2] = 46 > 30: compact
    expect(backend.summarizationCalls, hasLength(1));
    expect(
      backend.summarizationCalls.first.map((m) => m.text),
      ['a' * 40, 'reply'], // oldest fold into the summary
    );
    // The request carries only the verbatim tail + the summary.
    expect(backend.calls.last.map((m) => m.text), ['b' * 40]);
    expect(backend.summaryPassed.last, 'SUMMARY');
    expect(compactionEvents, [('SUMMARY', 2)]);

    // The full history is still on screen.
    expect(find.text('a' * 40), findsOneWidget);
    expect(find.text('b' * 40), findsOneWidget);
  });

  testWidgets('/cls wipes the compaction state too', (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      summarizer: (_) async => 'SUMMARY',
    );
    final compactionEvents = <(String?, int)>[];
    await pumpChat(
      tester,
      backend,
      onCompaction: (s, i) => compactionEvents.add((s, i)),
    );

    await send(tester, 'a' * 40);
    await send(tester, 'b' * 40); // compaction fires
    expect(compactionEvents, hasLength(1));

    await send(tester, '/cls');
    expect(compactionEvents.last, (null, 0));

    // The next send goes out with no summary and the full (fresh)
    // history.
    await send(tester, 'c' * 40);
    expect(backend.summaryPassed.last, isNull);
    expect(backend.calls.last.map((m) => m.text), ['c' * 40]);
  });
}
