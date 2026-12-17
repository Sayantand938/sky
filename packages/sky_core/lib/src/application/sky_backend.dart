import 'dart:async';

import '../domain/chat_contract.dart';
import '../domain/chat_message.dart';
import '../domain/reply_engine.dart';
import 'action_response.dart';
import 'action_service.dart';
import '../domain/settings.dart';
import 'api_failure.dart';
import 'chat_service.dart';
import 'settings_service.dart';

/// Events emitted by [SkyBackend.sendMessage], mirroring the SSE stream the
/// web adapter serves.
sealed class SkyChatEvent {
  const SkyChatEvent();
}

final class SkyChatStatus extends SkyChatEvent {
  const SkyChatStatus(this.phase, this.round);

  final String phase;
  final int round;
}

final class SkyChatDelta extends SkyChatEvent {
  const SkyChatDelta(this.text);

  final String text;
}

final class SkyChatReset extends SkyChatEvent {
  const SkyChatReset();
}

final class SkyChatDone extends SkyChatEvent {
  const SkyChatDone(this.sent);

  final SentExchange sent;
}

final class SkyChatError extends SkyChatEvent {
  const SkyChatError(this.failure);

  final ApiFailure failure;
}

/// Typed boundary over the chat and action services.
///
/// Flutter calls this directly over the embedded core. The HTTP adapter wraps
/// the same methods as JSON/SSE; neither client holds business rules.
class SkyBackend {
  SkyBackend({
    required ChatService chat,
    required ActionService actions,
    required SettingsService settings,
    Future<void> Function()? onClose,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  })  : _chat = chat,
        _actions = actions,
        _settings = settings,
        _onClose = onClose,
        _onUnexpectedError = onUnexpectedError;

  final ChatService _chat;
  final ActionService _actions;
  final SettingsService _settings;
  final Future<void> Function()? _onClose;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  ChatContract get contract => ChatContract.current;

  Future<ChatPage> loadChat() => _chat.list();

  Future<ChatPage> clearConversation() => _chat.clear();

  Future<SentExchange> sendOnce({
    required String id,
    required String text,
    String? apiKey,
  }) =>
      _chat.send(id: id, text: text, apiKey: apiKey);

  Future<ModelCatalog> models({String? apiKey}) =>
      _chat.models(apiKey: apiKey);

  Future<ActionResponse> confirmAction(String id) =>
      _actions.confirmResponse(id);

  Future<ActionResponse> cancelAction(String id) =>
      _actions.cancelResponse(id);

  Future<AppSettings> loadSettings() => _settings.load();

  /// Null fields keep stored values (partial PATCH).
  Future<AppSettings> patchSettings({String? theme, String? model}) =>
      _settings.patch(theme: theme, model: model);

  Future<AppSettings> setTheme(ThemePreference theme) =>
      _settings.setTheme(theme);

  Future<AppSettings> setModel(ChatModel model) =>
      _settings.setModel(model);

  /// Streams one turn with the same validation, idempotency, storage and
  /// ordering as the HTTP SSE route.
  Stream<SkyChatEvent> sendMessage({
    required String id,
    required String text,
    String? apiKey,
  }) {
    final controller = StreamController<SkyChatEvent>();
    var ended = false;

    void add(SkyChatEvent event) {
      if (ended || controller.isClosed) return;
      controller.add(event);
    }

    Future<void> run() async {
      final sink = ReplySink(
        onDelta: (delta) => add(SkyChatDelta(delta)),
        onReset: () => add(const SkyChatReset()),
        onStatus: (phase, round) => add(SkyChatStatus(phase, round)),
      );
      try {
        final sent = await _chat.send(
          id: id,
          text: text,
          apiKey: apiKey,
          sink: sink,
        );
        add(SkyChatDone(sent));
      } on ApiFailure catch (failure) {
        add(SkyChatError(failure));
      } on Object catch (error, stack) {
        _onUnexpectedError?.call(error, stack);
        add(const SkyChatError(ApiFailure(500, 'Internal server error.')));
      } finally {
        ended = true;
        await controller.close();
      }
    }

    unawaited(run());
    return controller.stream;
  }

  Future<void> close() async {
    await _onClose?.call();
  }
}
