import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/features/chat/chat_screen.dart';
import 'package:sky_flutter/features/chat/composer.dart';
import 'package:sky_flutter/features/chat/format.dart';
import 'package:sky_flutter/features/chat/message_list.dart';
import 'package:sky_flutter/shared/ui/sky_button.dart';

import 'chat_test_support.dart';
import 'test_support.dart';

Finder _sendButton() => find.descendant(
  of: find.byType(Composer),
  matching: find.byType(SkyButton),
);

TextField _composerField(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

Finder _waitingForSky() => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics && widget.properties.label == 'Waiting for Sky',
);

Future<void> _pressEnter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
}

void main() {
  testWidgets('empty state, header and settings callback', (tester) async {
    final api = FakeSkyApi();
    var openedSettings = 0;
    await tester.pumpWidget(
      testApp(ChatHarness(api: api, onOpenSettings: () => openedSettings++)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sky'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('0 messages'), findsOneWidget);
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(find.text('Ask Sky anything to get started.'), findsOneWidget);
    expect(find.text('Say hello'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Open settings'));
    await tester.pump();
    expect(openedSettings, 1);
  });

  testWidgets('header count comes from totalMessages, not list length', (
    tester,
  ) async {
    final api = FakeSkyApi();
    api.page = ChatPage(
      messages: [userMessage('m1', 'hello'), botMessage('m1-reply', 'Hi')],
      totalMessages: 7,
    );
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('7 messages'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('hello'), findsOneWidget);
    expect(find.text('Hi'), findsOneWidget);

    api.page = ChatPage(messages: [botMessage('m2', 'One')], totalMessages: 1);
    final key = GlobalKey<ChatHarnessState>();
    await tester.pumpWidget(testApp(ChatHarness(key: key, api: api)));
    await tester.pumpAndSettle();
    expect(find.text('1 message'), findsOneWidget);
  });

  testWidgets('loading skeleton disables composer and sets connecting copy', (
    tester,
  ) async {
    final gate = Completer<ChatPage>();
    final api = FakeSkyApi();
    api.loadHandler = () => gate.future;
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text('Loading'), findsOneWidget);
    expect(find.bySemanticsLabel('Loading conversation'), findsOneWidget);
    expect(_composerField(tester).enabled, isFalse);
    expect(tester.widget<SkyButton>(_sendButton()).onPressed, isNull);

    gate.complete(const ChatPage(messages: [], totalMessages: 0));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(_composerField(tester).enabled, isTrue);
    expect(tester.widget<SkyButton>(_sendButton()).onPressed, isNotNull);
  });

  testWidgets('offline state shows error, retry and disables composer', (
    tester,
  ) async {
    final api = FakeSkyApi();
    var loads = 0;
    api.loadHandler = () async {
      loads++;
      if (loads == 1) {
        throw const ApiFailure(
          503,
          'Could not reach the backend. Start it with npm run server, then retry.',
        );
      }
      return const ChatPage(messages: [], totalMessages: 0);
    };
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Sky is offline.'), findsOneWidget);
    expect(
      find.text(
        'Could not reach the backend. Start it with npm run server, then retry.',
      ),
      findsOneWidget,
    );
    expect(find.text('Offline'), findsNWidgets(2));
    expect(_composerField(tester).enabled, isFalse);
    expect(find.text('Say hello'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
  });

  testWidgets('Enter sends, streams delta/reset/done, and updates count', (
    tester,
  ) async {
    final events = StreamController<SkyChatEvent>();
    final api = FakeSkyApi();
    api.sendHandler = ({
      required String id,
      required String text,
      String? apiKey,
    }) => events.stream;
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'hello');
    await _pressEnter(tester);
    expect(api.sent.single.text, 'hello');
    expect(find.text('hello'), findsOneWidget);
    expect(_waitingForSky(), findsOneWidget);
    expect(find.text('1 message'), findsOneWidget);
    expect(_composerField(tester).enabled, isTrue);
    expect(tester.widget<SkyButton>(_sendButton()).onPressed, isNull);
    expect(_composerField(tester).controller!.text, isEmpty);

    events.add(const SkyChatDelta('Hi'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Hi'), findsOneWidget);
    expect(_waitingForSky(), findsNothing);

    events.add(const SkyChatReset());
    await tester.pump();
    expect(_waitingForSky(), findsOneWidget);
    expect(find.text('Hi'), findsNothing);

    events.add(const SkyChatDelta('Final **answer**'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Final'), findsOneWidget);

    final sent = api.sent.single;
    events.add(
      SkyChatDone(
        SentExchange(
          exchange: ChatExchange(
            userMessage: userMessage(sent.id, 'hello'),
            replyMessage: botMessage('${sent.id}-reply', 'Final answer'),
          ),
          totalMessages: 2,
        ),
      ),
    );
    unawaited(events.close());
    await tester.pumpAndSettle();
    expect(find.text('2 messages'), findsOneWidget);
    expect(_composerField(tester).enabled, isTrue);
    expect(tester.widget<SkyButton>(_sendButton()).onPressed, isNotNull);
    expect(_composerField(tester).controller!.text, isEmpty);
  });

  testWidgets('Shift+Enter inserts a newline instead of sending', (
    tester,
  ) async {
    final api = FakeSkyApi();
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'line1');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(api.sent, isEmpty);
    expect(_composerField(tester).maxLines, isNull);
    expect(_composerField(tester).keyboardType, TextInputType.multiline);
    expect(_composerField(tester).controller!.text, 'line1');
  });

  testWidgets(
    'blank submission shows backend text error, restores draft and focuses',
    (tester) async {
      final events = StreamController<SkyChatEvent>();
      final api = FakeSkyApi();
      api.sendHandler = ({
        required String id,
        required String text,
        String? apiKey,
      }) => events.stream;
      await tester.pumpWidget(testApp(ChatHarness(api: api)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await _pressEnter(tester);
      expect(api.sent.single.text, isEmpty);
      events.add(
        const SkyChatError(ApiFailure(400, 'Message is required.', 'text')),
      );
      unawaited(events.close());
      await tester.pumpAndSettle();
      expect(find.text('Message is required.'), findsOneWidget);
      expect(find.text('0 messages'), findsOneWidget);
      expect(_composerField(tester).focusNode!.hasFocus, isTrue);
      expect(_composerField(tester).controller!.text, isEmpty);
    },
  );

  testWidgets('/new clears conversation and draft, then refocuses', (
    tester,
  ) async {
    final api = FakeSkyApi();
    api.page = ChatPage(
      messages: [userMessage('m1', 'hello'), botMessage('m1-reply', 'Hi')],
      totalMessages: 2,
    );
    var clears = 0;
    api.clearHandler = () async {
      clears++;
      return const ChatPage(messages: [], totalMessages: 0);
    };
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('2 messages'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  /new  ');
    await _pressEnter(tester);
    await tester.pumpAndSettle();
    expect(clears, 0, reason: 'nothing is erased before confirming');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(clears, 0);
    expect(find.text('2 messages'), findsOneWidget);
    expect(_composerField(tester).controller!.text, '  /new  ');

    await _pressEnter(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete chat'));
    await tester.pumpAndSettle();
    expect(clears, 1);
    expect(find.text('0 messages'), findsOneWidget);
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(_composerField(tester).controller!.text, isEmpty);
    expect(_composerField(tester).focusNode!.hasFocus, isTrue);
  });

  testWidgets(
    'confirm action shows Working… and disables both buttons until done',
    (tester) async {
      final action = pendingAction('a1');
      final api = FakeSkyApi();
      api.page = ChatPage(
        messages: [
          userMessage('m1', 'delete it'),
          botMessage('m1-reply', 'Confirm?', actions: [action]),
        ],
        totalMessages: 2,
      );
      final gate = Completer<ActionResponse>();
      String? confirmedId;
      api.confirmHandler = (id) {
        confirmedId = id;
        return gate.future;
      };
      await tester.pumpWidget(testApp(ChatHarness(api: api)));
      await tester.pumpAndSettle();
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('2 messages'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pump();
      expect(confirmedId, 'a1');
      expect(find.text('Working…'), findsOneWidget);
      expect(
        tester
            .widget<SkyButton>(
              find.ancestor(
                of: find.text('Working…'),
                matching: find.byType(SkyButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<SkyButton>(
              find.ancestor(
                of: find.text('Cancel'),
                matching: find.byType(SkyButton),
              ),
            )
            .onPressed,
        isNull,
      );

      gate.complete(
        ActionResponse(
          action: action.copyWith(status: PendingActionStatus.confirmed),
          message: botMessage('action-a1', 'Done.'),
          totalMessages: 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Working…'), findsNothing);
      expect(find.text('Confirm'), findsNothing);
      expect(find.text('Done.'), findsOneWidget);
      expect(find.text('3 messages'), findsOneWidget);
    },
  );

  testWidgets('cancel action calls controller and renders Cancelled status', (
    tester,
  ) async {
    final action = pendingAction('a2');
    final api = FakeSkyApi();
    api.page = ChatPage(
      messages: [
        botMessage('m1-reply', 'Confirm?', actions: [action]),
      ],
      totalMessages: 1,
    );
    String? cancelledId;
    api.cancelHandler = (id) async {
      cancelledId = id;
      return ActionResponse(
        action: action.copyWith(status: PendingActionStatus.cancelled),
        message: null,
        totalMessages: 1,
      );
    };
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(cancelledId, 'a2');
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Confirm'), findsNothing);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('non-pending action statuses render labels', (tester) async {
    final api = FakeSkyApi();
    api.page = ChatPage(
      messages: [
        botMessage(
          'm1-reply',
          'Results:',
          actions: [
            pendingAction('a1', status: PendingActionStatus.confirmed),
            pendingAction('a2', status: PendingActionStatus.cancelled),
            pendingAction('a3', status: PendingActionStatus.expired),
            pendingAction('a4', status: PendingActionStatus.failed),
          ],
        ),
      ],
      totalMessages: 1,
    );
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Expired'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
  });

  testWidgets('empty Say hello sends hello and waits for done', (tester) async {
    final events = StreamController<SkyChatEvent>();
    final api = FakeSkyApi();
    api.sendHandler = ({
      required String id,
      required String text,
      String? apiKey,
    }) => events.stream;
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Say hello'));
    await tester.pump();
    expect(api.sent.single.text, 'hello');
    expect(_waitingForSky(), findsOneWidget);
    final sent = api.sent.single;
    events.add(
      SkyChatDone(
        SentExchange(
          exchange: ChatExchange(
            userMessage: userMessage(sent.id, 'hello'),
            replyMessage: botMessage('${sent.id}-reply', 'Hi'),
          ),
          totalMessages: 2,
        ),
      ),
    );
    unawaited(events.close());
    await tester.pumpAndSettle();
    expect(find.text('2 messages'), findsOneWidget);
  });

  testWidgets('max length comes from the contract and shows no counter', (
    tester,
  ) async {
    const contract = ChatContract(
      idMaxLength: 16,
      textMaxLength: 8,
      defaultModel: 'model',
      defaultModelName: 'Model',
    );
    final api = FakeSkyApi(contract: contract);
    await tester.pumpWidget(testApp(ChatHarness(api: api)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '1234567890');
    await tester.pump();
    expect(_composerField(tester).controller!.text, '12345678');
    expect(find.text('8/8'), findsNothing);
    expect(_composerField(tester).maxLength, 8);
  });

  testWidgets('reduced motion disables entry/dot/scroll animations', (
    tester,
  ) async {
    final events = StreamController<SkyChatEvent>();
    final api = FakeSkyApi();
    api.sendHandler = ({
      required String id,
      required String text,
      String? apiKey,
    }) => events.stream;
    addTearDown(events.close);
    api.page = ChatPage(
      messages: [botMessage('m1-reply', 'Hello')],
      totalMessages: 1,
    );
    await tester.pumpWidget(
      testApp(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: ChatHarness(api: api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MessageList),
        matching: find.byType(TweenAnimationBuilder<double>),
      ),
      findsNothing,
    );
    await tester.enterText(find.byType(TextField), 'again');
    await _pressEnter(tester);
    await tester.pumpAndSettle();
    expect(_waitingForSky(), findsOneWidget);
  });

  testWidgets('direct ChatScreen disabled rules while isSending empty', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        ChatScreen(
          isLoading: false,
          loadError: null,
          onRetry: () {},
          messages: const [],
          totalMessages: 0,
          contract: ChatContract.current,
          isSending: true,
          sendError: null,
          busyActionId: null,
          onConfirmAction: (_) async => false,
          onCancelAction: (_) async => false,
          onSend: (_) async => false,
          onNew: () async => false,
          onOpenSettings: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Sending…'), findsOneWidget);
    expect(find.text('Say hello'), findsNothing);
    expect(_composerField(tester).enabled, isTrue);
    expect(tester.widget<SkyButton>(_sendButton()).onPressed, isNull);
  });

  test('format helpers match web copy', () {
    expect(messageCountLabel(0), '0 messages');
    expect(messageCountLabel(1), '1 message');
    expect(messageCountLabel(12), '12 messages');
    expect(messageAuthorLabel(MessageRole.bot), 'Sky');
    expect(messageAuthorLabel(MessageRole.user), 'You');
    expect(formatMessageTime(DateTime(2026, 12, 15, 0, 5)), '12:05 AM');
    expect(formatMessageTime(DateTime(2026, 12, 15, 10, 5)), '10:05 AM');
    expect(formatMessageTime(DateTime(2026, 12, 15, 12, 0)), '12:00 PM');
    expect(formatMessageTime(DateTime(2026, 12, 15, 23, 59)), '11:59 PM');
  });
}
