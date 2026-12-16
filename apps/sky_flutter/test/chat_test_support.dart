import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_flutter/data/sky_api.dart';
import 'package:sky_flutter/features/chat/chat_controller.dart';
import 'package:sky_flutter/features/chat/chat_screen.dart';

/// Stateful harness wiring the real ChatController into [ChatScreen], mirroring
/// the production wiring in app.dart.
class ChatHarness extends StatefulWidget {
  const ChatHarness({
    super.key,
    required this.api,
    this.autoLoad = true,
    this.onOpenSettings,
  });

  final SkyApi api;
  final bool autoLoad;
  final VoidCallback? onOpenSettings;

  @override
  State<ChatHarness> createState() => ChatHarnessState();
}

class ChatHarnessState extends State<ChatHarness> {
  late final ChatController chat = ChatController(
    widget.api,
    autoLoad: widget.autoLoad,
  );

  @override
  void dispose() {
    chat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: chat,
      builder: (context, _) => ChatScreen(
        isLoading: chat.isLoading,
        loadError: chat.loadError,
        onRetry: chat.refresh,
        messages: chat.messages,
        totalMessages: chat.totalMessages,
        contract: chat.contract,
        isSending: chat.isSending,
        sendError: chat.sendError,
        busyActionId: chat.busyActionId,
        onConfirmAction: chat.confirmAction,
        onCancelAction: chat.cancelAction,
        onSend: chat.send,
        onNew: chat.newChat,
        onOpenSettings: widget.onOpenSettings ?? () {},
      ),
    );
  }
}

ChatMessage userMessage(String id, String text, {DateTime? createdAt}) =>
    ChatMessage(
      id: id,
      role: MessageRole.user,
      text: text,
      createdAt: createdAt ?? DateTime(2026, 12, 15, 10),
    );

ChatMessage botMessage(
  String id,
  String text, {
  DateTime? createdAt,
  List<PendingAction> actions = const [],
}) => ChatMessage(
  id: id,
  role: MessageRole.bot,
  text: text,
  createdAt: createdAt ?? DateTime(2026, 12, 15, 10, 0, 1),
  actions: actions,
);

PendingAction pendingAction(
  String id, {
  String replyMessageId = 'm1-reply',
  PendingActionStatus status = PendingActionStatus.pending,
  String summary = 'Delete transaction?',
}) => PendingAction(
  id: id,
  replyMessageId: replyMessageId,
  tool: 'finance',
  arguments: const {'op': 'delete', 'id': 'txn_1'},
  summary: summary,
  status: status,
  createdAt: DateTime(2026, 12, 15, 10),
  expiresAt: DateTime(2026, 12, 15, 10, 15),
);
