import '../domain/chat_message.dart';
import '../domain/pending_action.dart';

/// Typed result of confirming or cancelling a parked action.
class ActionResponse {
  const ActionResponse({
    required this.action,
    required this.message,
    required this.totalMessages,
  });

  final PendingAction action;
  final ChatMessage? message;
  final int totalMessages;

  Map<String, Object?> toJson() => {
        'action': action.toJson(),
        if (message != null) 'message': message!.toJson(),
        'totalMessages': totalMessages,
      };
}
