import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/features/chat/chat_controller.dart';
import 'package:sky_flutter/features/settings/settings_controller.dart';

import 'test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ChatController loads chat and exposes facade contract', () async {
    final api = FakeSkyApi();
    final messages = [
      ChatMessage(
        id: 'm1',
        role: MessageRole.user,
        text: 'hello',
        createdAt: DateTime.utc(2026, 12, 15, 10),
      ),
      ChatMessage(
        id: 'm1-reply',
        role: MessageRole.bot,
        text: 'Hi',
        createdAt: DateTime.utc(2026, 12, 15, 10, 0, 1),
      ),
    ];
    api.page = ChatPage(messages: messages, totalMessages: 2);
    final chat = ChatController(api, autoLoad: false);
    expect(chat.contract.defaultModel, ReplyEngine.defaultModel);
    expect(chat.contract.textMaxLength, MessageLimits.textMaxLength);
    await chat.refresh();
    expect(chat.isLoading, false);
    expect(chat.loadError, isNull);
    expect(chat.messages, hasLength(2));
    expect(chat.totalMessages, 2);
    chat.dispose();
  });

  test('ChatController maps load failures', () async {
    final api = FakeSkyApi();
    api.loadHandler = () async => throw const ApiFailure(500, 'db down');
    final chat = ChatController(api, autoLoad: false);
    await chat.refresh();
    expect(chat.isLoading, false);
    expect(chat.loadError, 'db down');
    chat.dispose();
  });

  testWidgets('ChatController batches deltas per frame and applies done', (
    tester,
  ) async {
    final api = FakeSkyApi();
    final events = StreamController<SkyChatEvent>();
    api.sendHandler = ({
      required String id,
      required String text,
      String? apiKey,
    }) =>
        events.stream;
    final chat = ChatController(api, autoLoad: false);
    final future = chat.send('hello');
    await tester.pump();
    expect(chat.isSending, true);
    expect(chat.messages.map((m) => m.text), ['hello', '']);

    events.add(const SkyChatStatus('thinking', 0));
    events.add(const SkyChatDelta('Hi'));
    await tester.pump();
    await tester.pump();
    expect(chat.messages.last.text, 'Hi');

    events.add(const SkyChatDelta(' there'));
    await tester.pump();
    await tester.pump();
    expect(chat.messages.last.text, 'Hi there');

    events.add(const SkyChatReset());
    await tester.pump();
    await tester.pump();
    expect(chat.messages.last.text, '');

    events.add(const SkyChatDelta('Final'));
    await tester.pump();
    await tester.pump();
    expect(chat.messages.last.text, 'Final');

    final sent = SentExchange(
      exchange: ChatExchange(
        userMessage: chat.messages.first,
        replyMessage: ChatMessage(
          id: '${chat.messages.first.id}-reply',
          role: MessageRole.bot,
          text: 'Final',
          createdAt: DateTime.utc(2026, 12, 15, 10, 0, 1),
        ),
      ),
      totalMessages: 2,
    );
    events.add(SkyChatDone(sent));
    unawaited(events.close());
    await tester.pump();
    await tester.pump();
    expect(await future, isTrue);
    expect(chat.isSending, false);
    expect(chat.messages, hasLength(2));
    expect(chat.messages.last.text, 'Final');
    expect(chat.totalMessages, 2);
    expect(api.sent.single.text, 'hello');
    chat.dispose();
  });

  testWidgets('ChatController error event removes optimistic messages', (
    tester,
  ) async {
    final api = FakeSkyApi();
    final events = StreamController<SkyChatEvent>();
    api.sendHandler = ({
      required String id,
      required String text,
      String? apiKey,
    }) =>
        events.stream;
    final chat = ChatController(api, autoLoad: false);
    final future = chat.send('hello');
    await tester.pump();
    expect(chat.messages, hasLength(2));
    events.add(const SkyChatError(ApiFailure(400, 'Bad text.', 'text')));
    unawaited(events.close());
    await tester.pump();
    await tester.pump();
    expect(await future, isFalse);
    expect(chat.messages, isEmpty);
    expect(chat.sendError?.field, 'text');
    expect(chat.sendError?.message, 'Bad text.');
    expect(chat.isSending, false);
    chat.dispose();
  });

  test('ChatController merges action responses and clears chat', () async {
    final api = FakeSkyApi();
    final action = PendingAction(
      id: 'a1',
      replyMessageId: 'm1-reply',
      tool: 'finance',
      arguments: const {'op': 'delete', 'id': 'txn_1'},
      summary: 'Delete?',
      status: PendingActionStatus.pending,
      createdAt: DateTime.utc(2026, 12, 15, 10),
      expiresAt: DateTime.utc(2026, 12, 15, 10, 15),
    );
    api.page = ChatPage(
      messages: [
        ChatMessage(
          id: 'm1',
          role: MessageRole.user,
          text: 'delete',
          createdAt: DateTime.utc(2026, 12, 15, 10),
        ),
        ChatMessage(
          id: 'm1-reply',
          role: MessageRole.bot,
          text: 'Confirm?',
          createdAt: DateTime.utc(2026, 12, 15, 10, 0, 1),
          actions: [action],
        ),
      ],
      totalMessages: 2,
    );
    api.confirmHandler = (id) async => ActionResponse(
          action: action.copyWith(status: PendingActionStatus.confirmed),
          message: ChatMessage(
            id: 'action-a1',
            role: MessageRole.bot,
            text: 'Done.',
            createdAt: DateTime.utc(2026, 12, 15, 10, 1),
          ),
          totalMessages: 3,
        );
    final chat = ChatController(api, autoLoad: false);
    await chat.refresh();
    final ok = await chat.confirmAction('a1');
    expect(ok, isTrue);
    expect(chat.busyActionId, isNull);
    expect(chat.messages[1].actions.single.status,
        PendingActionStatus.confirmed);
    expect(chat.messages.last.id, 'action-a1');
    expect(chat.totalMessages, 3);

    api.cancelHandler = (id) async =>
        throw const ApiFailure(409, 'Action is cancelled.');
    final failed = await chat.cancelAction('a1');
    expect(failed, isFalse);
    expect(chat.sendError?.message, 'Action is cancelled.');

    final cleared = await chat.newChat();
    expect(cleared, isTrue);
    expect(chat.messages, isEmpty);
    expect(chat.totalMessages, 0);
    chat.dispose();
  });

  test('SettingsController loads/persists theme and key; contract from facade',
      () async {
    final api = FakeSkyApi()
      ..settings = const AppSettings(theme: ThemePreference.dark);
    final store = MemorySettingsStore(theme: 'dark', apiKey: 'k-old');
    final settings = SettingsController(api, store);
    await settings.load();
    expect(settings.loaded, isTrue);
    expect(settings.themePreference, ThemePreference.dark);
    expect(settings.apiKey, 'k-old');
    expect(settings.defaultModel, ReplyEngine.defaultModel);
    expect(settings.defaultModelName, ReplyEngine.defaultModelName);
    expect(settings.contract.textMaxLength, MessageLimits.textMaxLength);

    await settings.setThemePreference(ThemePreference.light);
    expect(settings.themePreference, ThemePreference.light);
    expect(store.theme, 'light');

    await settings.setApiKey('k-new');
    expect(settings.apiKey, 'k-new');
    expect(store.apiKey, 'k-new');
    await settings.setApiKey('');
    expect(store.apiKey, '');
    settings.dispose();
  });
}
