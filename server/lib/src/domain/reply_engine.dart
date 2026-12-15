import 'chat_message.dart';

class ReplyException implements Exception {
  const ReplyException(this.message, {this.statusCode = 502});

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}

class ModelInfo {
  const ModelInfo({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

class ModelCatalog {
  const ModelCatalog({required this.defaultModel, required this.models});

  final String defaultModel;
  final List<ModelInfo> models;

  Map<String, Object?> toJson() => {
        'defaultModel': defaultModel,
        'models': [for (final model in models) model.toJson()],
      };
}

abstract interface class ReplyEngine {
  static const String defaultModel = 'deepseek-v4.1-flash';
  static const String defaultModelName = 'DeepSeek V4.1 Flash 1214';

  Future<String> replyTo(
    List<ChatMessage> messages, {
    String? apiKey,
    String? model,
  });

  Future<ModelCatalog> listModels({String? apiKey});
}
