import 'reply_engine.dart';
import 'validate_message.dart';

/// The part of the backend contract the chat UI needs.
///
/// Values come straight from the domain constants and are exposed through the
/// facade, so clients never copy limits or the default model.
class ChatContract {
  const ChatContract({
    required this.idMaxLength,
    required this.textMaxLength,
    required this.defaultModel,
    required this.defaultModelName,
  });

  static const ChatContract current = ChatContract(
    idMaxLength: MessageLimits.idMaxLength,
    textMaxLength: MessageLimits.textMaxLength,
    defaultModel: ReplyEngine.defaultModel,
    defaultModelName: ReplyEngine.defaultModelName,
  );

  final int idMaxLength;
  final int textMaxLength;
  final String defaultModel;
  final String defaultModelName;

  Map<String, Object?> toJson() => {
        'idMaxLength': idMaxLength,
        'textMaxLength': textMaxLength,
        'defaultModel': defaultModel,
        'defaultModelName': defaultModelName,
      };
}
