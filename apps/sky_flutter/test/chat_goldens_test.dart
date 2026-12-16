import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/features/chat/chat_screen.dart';
import 'package:sky_flutter/theme/app_theme.dart';

import 'chat_test_support.dart';
import 'test_support.dart';

const _captureKey = Key('chat-capture');

ChatScreen _screen({
  bool isLoading = false,
  String? loadError,
  List<ChatMessage> messages = const [],
  int totalMessages = 0,
  bool isSending = false,
  ApiFailure? sendError,
  String? busyActionId,
}) => ChatScreen(
  isLoading: isLoading,
  loadError: loadError,
  onRetry: () {},
  messages: messages,
  totalMessages: totalMessages,
  contract: ChatContract.current,
  isSending: isSending,
  sendError: sendError,
  busyActionId: busyActionId,
  onConfirmAction: (_) async => false,
  onCancelAction: (_) async => false,
  onSend: (_) async => false,
  onNew: () async => false,
  onOpenSettings: () {},
);

Future<void> _expectGolden(
  WidgetTester tester,
  Widget screen,
  String path, {
  required SkyColors colors,
  Size size = const Size(390, 844),
  bool settle = true,
  Duration? pumpFor,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      RepaintBoundary(
        key: _captureKey,
        child: SizedBox.expand(child: screen),
      ),
      colors: colors,
    ),
  );
  if (pumpFor != null) {
    await tester.pump(pumpFor);
  } else if (settle) {
    await tester.pumpAndSettle();
  }
  await expectLater(find.byKey(_captureKey), matchesGoldenFile(path));
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

Widget _loadingScreen() => _screen(isLoading: true);

Widget _emptyScreen() => _screen();

Widget _offlineScreen() => _screen(
  loadError:
      'Could not reach the backend. Start it with npm run server, then retry.',
);

Widget _conversationScreen() => _screen(
  totalMessages: 4,
  messages: [
    userMessage('m1', 'Hello Sky', createdAt: DateTime(2026, 12, 15, 10, 2)),
    botMessage('m1-reply', '''## Today's summary

Here is **what happened**:

- Coffee — `\$4.50`
- Lunch — `\$12.00`

> Total spent: **\$16.50**''', createdAt: DateTime(2026, 12, 15, 10, 2)),
    userMessage(
      'm2',
      'Can you also check the market close and summarize the top movers for me?',
      createdAt: DateTime(2026, 12, 15, 10, 3),
    ),
    botMessage(
      'm2-reply',
      'Sure — see the [market notes](https://example.com) and the **top 3 movers** above.',
      createdAt: DateTime(2026, 12, 15, 10, 3),
    ),
  ],
);

Widget _actionsScreen() {
  final reply = botMessage(
    'm1-reply',
    'This will delete **Coffee — \$4.50**. Confirm?',
    createdAt: DateTime(2026, 12, 15, 10, 4),
    actions: [
      pendingAction('a1', replyMessageId: 'm1-reply'),
      pendingAction(
        'a2',
        replyMessageId: 'm1-reply',
        status: PendingActionStatus.confirmed,
      ),
      pendingAction(
        'a3',
        replyMessageId: 'm1-reply',
        status: PendingActionStatus.expired,
      ),
    ],
  );
  return _screen(
    totalMessages: 2,
    messages: [
      userMessage(
        'm1',
        'Delete my coffee transaction.',
        createdAt: DateTime(2026, 12, 15, 10, 4),
      ),
      reply,
    ],
  );
}

Widget _streamingScreen() => _screen(
  totalMessages: 2,
  isSending: true,
  messages: [
    userMessage('m1', 'hello', createdAt: DateTime(2026, 12, 15, 10, 5)),
    botMessage('m1-reply', '', createdAt: DateTime(2026, 12, 15, 10, 5)),
  ],
);

Widget _errorScreen() => _screen(
  totalMessages: 2,
  sendError: const ApiFailure(400, 'Message is required.', 'text'),
  messages: [
    userMessage('m1', 'hello', createdAt: DateTime(2026, 12, 15, 10, 6)),
    botMessage(
      'm1-reply',
      'Hi there!',
      createdAt: DateTime(2026, 12, 15, 10, 6),
    ),
  ],
);

void main() {
  const themes = <String, SkyColors>{
    'dark': SkyColors.dark,
    'light': SkyColors.light,
  };
  for (final theme in themes.entries) {
    final themeName = theme.key;
    final colors = theme.value;

    testWidgets('golden chat loading $themeName', (tester) async {
      await _expectGolden(
        tester,
        _loadingScreen(),
        'goldens/chat/loading_$themeName.png',
        colors: colors,
        pumpFor: const Duration(milliseconds: 1),
      );
    });

    testWidgets('golden chat empty $themeName', (tester) async {
      await _expectGolden(
        tester,
        _emptyScreen(),
        'goldens/chat/empty_$themeName.png',
        colors: colors,
      );
    });

    testWidgets('golden chat offline $themeName', (tester) async {
      await _expectGolden(
        tester,
        _offlineScreen(),
        'goldens/chat/offline_$themeName.png',
        colors: colors,
      );
    });

    testWidgets('golden chat conversation $themeName', (tester) async {
      await _expectGolden(
        tester,
        _conversationScreen(),
        'goldens/chat/conversation_$themeName.png',
        colors: colors,
      );
    });

    testWidgets('golden chat actions $themeName', (tester) async {
      await _expectGolden(
        tester,
        _actionsScreen(),
        'goldens/chat/actions_$themeName.png',
        colors: colors,
      );
    });

    testWidgets('golden chat streaming $themeName', (tester) async {
      await _expectGolden(
        tester,
        _streamingScreen(),
        'goldens/chat/streaming_$themeName.png',
        colors: colors,
        pumpFor: const Duration(milliseconds: 500),
      );
    });

    testWidgets('golden chat send error $themeName', (tester) async {
      await _expectGolden(
        tester,
        _errorScreen(),
        'goldens/chat/error_$themeName.png',
        colors: colors,
      );
    });

    testWidgets('golden chat desktop conversation $themeName', (tester) async {
      await _expectGolden(
        tester,
        _conversationScreen(),
        'goldens/chat/conversation_desktop_$themeName.png',
        colors: colors,
        size: const Size(1280, 900),
      );
    });

    testWidgets('golden chat desktop empty $themeName', (tester) async {
      await _expectGolden(
        tester,
        _emptyScreen(),
        'goldens/chat/empty_desktop_$themeName.png',
        colors: colors,
        size: const Size(1280, 900),
      );
    });
  }
}
