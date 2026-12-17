import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/data/settings_store.dart';
import 'package:sky_flutter/data/sky_api.dart';
import 'package:sky_flutter/theme/app_theme.dart';

Widget testApp(Widget child, {SkyColors colors = SkyColors.dark}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: skyThemeData(colors),
    home: Material(
      color: colors.canvas,
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: 'JetBrainsMono',
          fontSize: 16,
          color: colors.ink,
        ),
        child: child,
      ),
    ),
  );
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore({this.theme, this.apiKey});

  String? theme;
  String? apiKey;

  @override
  Future<String?> readTheme() async => theme;

  @override
  Future<void> writeTheme(String preference) async => theme = preference;

  @override
  Future<String?> readApiKey() async => apiKey;

  @override
  Future<void> writeApiKey(String key) async => apiKey = key;
}

class FakeSkyApi implements SkyApi {
  FakeSkyApi({ChatContract? contract})
    : contract = contract ?? ChatContract.current;

  @override
  final ChatContract contract;

  ChatPage page = const ChatPage(messages: [], totalMessages: 0);
  AppSettings settings = AppSettings.defaults;
  Future<ChatPage> Function()? loadHandler;
  Future<ChatPage> Function()? clearHandler;
  Future<ActionResponse> Function(String id)? confirmHandler;
  Future<ActionResponse> Function(String id)? cancelHandler;
  Stream<SkyChatEvent> Function({
    required String id,
    required String text,
    String? apiKey,
  })?
  sendHandler;

  final List<({String id, String text, String? apiKey})> sent = [];
  bool closed = false;

  @override
  Future<ChatPage> loadChat() async =>
      loadHandler == null ? page : await loadHandler!();

  @override
  Stream<SkyChatEvent> sendMessage({
    required String id,
    required String text,
    String? apiKey,
  }) {
    sent.add((id: id, text: text, apiKey: apiKey));
    final handler = sendHandler;
    if (handler != null) return handler(id: id, text: text, apiKey: apiKey);
    return Stream<SkyChatEvent>.fromIterable([
      SkyChatDone(
        SentExchange(
          exchange: ChatExchange(
            userMessage: ChatMessage(
              id: id,
              role: MessageRole.user,
              text: text.trim(),
              createdAt: DateTime.utc(2026, 12, 15, 10),
            ),
            replyMessage: ChatMessage(
              id: '$id-reply',
              role: MessageRole.bot,
              text: 'Fake reply',
              createdAt: DateTime.utc(2026, 12, 15, 10, 0, 1),
            ),
          ),
          totalMessages: 2,
        ),
      ),
    ]);
  }

  @override
  Future<ActionResponse> confirmAction(String id) async {
    final handler = confirmHandler;
    if (handler == null) throw StateError('No confirm handler');
    return handler(id);
  }

  @override
  Future<ActionResponse> cancelAction(String id) async {
    final handler = cancelHandler;
    if (handler == null) throw StateError('No cancel handler');
    return handler(id);
  }

  @override
  Future<ChatPage> clearConversation() async => clearHandler == null
      ? const ChatPage(messages: [], totalMessages: 0)
      : await clearHandler!();

  @override
  Future<ModelCatalog> models({String? apiKey}) async =>
      const ModelCatalog(defaultModel: ReplyEngine.defaultModel, models: []);

  @override
  Future<AppSettings> loadSettings() async => settings;

  @override
  Future<AppSettings> patchSettings({String? theme, String? model}) async {
    if (theme != null) {
      final parsed = ThemePreference.tryParse(theme);
      if (parsed == null) {
        throw const ApiFailure(400, 'Unknown theme.', 'theme');
      }
      settings = settings.copyWith(theme: parsed);
    }
    if (model != null) {
      final parsedModel = ChatModel.tryParse(model);
      if (parsedModel == null) {
        throw const ApiFailure(400, 'Unknown model.', 'model');
      }
      settings = settings.copyWith(model: parsedModel);
    }
    return settings;
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

/// Convenience for fake streams that complete asynchronously.
Stream<SkyChatEvent> controlledEvents(
  StreamController<SkyChatEvent> controller,
) => controller.stream;
