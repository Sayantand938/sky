import 'package:sky_core/sky_core.dart';

/// Local adapter boundary over the embedded `SkyBackend` facade.
///
/// Controllers depend on this interface so tests can use an in-memory fake;
/// production delegates straight to `SkyBackend`. There is no HTTP/SSE layer.
abstract interface class SkyApi {
  ChatContract get contract;

  Future<ChatPage> loadChat();

  Stream<SkyChatEvent> sendMessage({
    required String id,
    required String text,
    String? apiKey,
  });

  Future<ActionResponse> confirmAction(String id);

  Future<ActionResponse> cancelAction(String id);

  Future<ChatPage> clearConversation();

  Future<ModelCatalog> models({String? apiKey});

  Future<AppSettings> loadSettings();

  Future<AppSettings> patchSettings({String? theme, String? model});

  Future<void> close();
}

/// Adapter that calls the embedded [SkyBackend] directly.
class SkyBackendApi implements SkyApi {
  SkyBackendApi(this._backend);

  final SkyBackend _backend;

  @override
  ChatContract get contract => _backend.contract;

  @override
  Future<ChatPage> loadChat() => _backend.loadChat();

  @override
  Stream<SkyChatEvent> sendMessage({
    required String id,
    required String text,
    String? apiKey,
  }) => _backend.sendMessage(id: id, text: text, apiKey: apiKey);

  @override
  Future<ActionResponse> confirmAction(String id) => _backend.confirmAction(id);

  @override
  Future<ActionResponse> cancelAction(String id) => _backend.cancelAction(id);

  @override
  Future<ChatPage> clearConversation() => _backend.clearConversation();

  @override
  Future<ModelCatalog> models({String? apiKey}) =>
      _backend.models(apiKey: apiKey);

  @override
  Future<AppSettings> loadSettings() => _backend.loadSettings();

  @override
  Future<AppSettings> patchSettings({String? theme, String? model}) =>
      _backend.patchSettings(theme: theme, model: model);

  @override
  Future<void> close() => _backend.close();
}
