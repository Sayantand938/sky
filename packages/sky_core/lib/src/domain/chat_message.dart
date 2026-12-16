import 'pending_action.dart';

enum MessageRole { user, bot }

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.createdAt,
    this.actions = const [],
  });

  final String id;
  final MessageRole role;
  final String text;
  final DateTime createdAt;
  final List<PendingAction> actions;

  ChatMessage copyWith({String? text, List<PendingAction>? actions}) =>
      ChatMessage(
        id: id,
        role: role,
        text: text ?? this.text,
        createdAt: createdAt,
        actions: actions ?? this.actions,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'role': role.name,
        'text': text,
        'createdAt': createdAt.toUtc().toIso8601String(),
        if (actions.isNotEmpty)
          'actions': [for (final action in actions) action.toJson()],
      };
}

class ChatExchange {
  const ChatExchange({required this.userMessage, required this.replyMessage});

  final ChatMessage userMessage;
  final ChatMessage replyMessage;

  Map<String, Object?> toJson() => {
        'userMessage': userMessage.toJson(),
        'replyMessage': replyMessage.toJson(),
      };
}

class SentExchange {
  const SentExchange({required this.exchange, required this.totalMessages});

  final ChatExchange exchange;
  final int totalMessages;

  Map<String, Object?> toJson() => {
        ...exchange.toJson(),
        'totalMessages': totalMessages,
      };
}

class ChatPage {
  const ChatPage({required this.messages, required this.totalMessages});

  final List<ChatMessage> messages;
  final int totalMessages;

  Map<String, Object?> toJson() => {
        'messages': [for (final message in messages) message.toJson()],
        'totalMessages': totalMessages,
      };
}
