import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/features/chat/chat_screen.dart';
import 'package:sky_flutter/theme/app_theme.dart';

import 'parity_support.dart';
import 'test_support.dart';

Future<void> _pumpChat(
  WidgetTester tester, {
  required List<ChatMessage> messages,
  required int totalMessages,
}) async {
  await tester.pumpWidget(
    testApp(
      ChatScreen(
        isLoading: false,
        loadError: null,
        onRetry: () {},
        messages: messages,
        totalMessages: totalMessages,
        contract: ChatContract.current,
        isSending: false,
        sendError: null,
        busyActionId: null,
        onConfirmAction: (_) async => false,
        onCancelAction: (_) async => false,
        onSend: (_) async => false,
        onNew: () async => false,
        onOpenSettings: () {},
      ),
      colors: SkyColors.light,
    ),
  );
  await tester.pumpAndSettle();
}

void _expectParity(
  WidgetTester tester,
  String screen,
  String viewport,
  Map<String, Rect> expected,
) {
  final failures = compareLandmarks(tester, expected);
  final passed = expected.length - failures.length;
  expect(
    passed / expected.length,
    greaterThanOrEqualTo(0.95),
    reason:
        '$screen $viewport: $passed/${expected.length} landmarks within 1px\n'
        '${failures.join('\n')}',
  );
  // ignore: avoid_print
  print(
    '$screen $viewport: $passed/${expected.length} landmarks within 1px'
    '${failures.isEmpty ? '' : ' — misses: ${failures.join('; ')}'}',
  );
}

void main() {
  final emptyViewports = readWebRects('chat_empty');
  for (final entry in emptyViewports.entries) {
    testWidgets('Chat empty landmarks within 1px of web at ${entry.key}', (
      tester,
    ) async {
      tester.view.physicalSize = viewportSize(entry.key);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpChat(tester, messages: const [], totalMessages: 0);
      _expectParity(tester, 'chat empty', entry.key, entry.value);
    });
  }

  final loadedMessages = [
    ChatMessage(
      id: 'tour-user',
      role: MessageRole.user,
      text: 'Hello Sky',
      createdAt: DateTime.utc(2026, 12, 15, 10),
    ),
    ChatMessage(
      id: 'tour-user-reply',
      role: MessageRole.bot,
      text: 'Hello! How can I help today?',
      createdAt: DateTime.utc(2026, 12, 15, 10, 0, 1),
    ),
  ];
  final loadedViewports = readWebRects('chat_loaded');
  for (final entry in loadedViewports.entries) {
    testWidgets(
      'Chat conversation landmarks within 1px of web at ${entry.key}',
      (tester) async {
        tester.view.physicalSize = viewportSize(entry.key);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _pumpChat(
          tester,
          messages: loadedMessages,
          totalMessages: loadedMessages.length,
        );
        _expectParity(tester, 'chat loaded', entry.key, entry.value);
      },
    );
  }
}
