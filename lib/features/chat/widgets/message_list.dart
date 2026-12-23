import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../../ui/ui.dart';

/// The scrolling message list.
///
/// The one and only message source is the driver's session (passed
/// in as [messages]), minus the bubbles still queued for the stagger
/// reveal ([hiddenIds]). Report markers ([[report:name.html]])
/// render as file cards; everything else as chat bubbles. The typing
/// indicator rides along as the topmost (reverse: true) row while
/// [skyTyping] is set.
class MessageList extends StatelessWidget {
  const MessageList({
    super.key,
    required this.messages,
    required this.hiddenIds,
    required this.scrollController,
    required this.skyTyping,
    this.onOpenReport,
  });

  /// The session's messages, newest last (the list renders reversed).
  final List<ChatMessage> messages;

  /// Ids of Sky messages not yet revealed by the stagger queue.
  final List<int> hiddenIds;

  final ScrollController scrollController;

  /// Whether Sky's reply is in flight (shows the typing indicator).
  final bool skyTyping;

  /// Opens a report file Sky sent. Returns null on success or an
  /// error message to show in a SnackBar. Null disables the Open
  /// button (tests).
  final Future<String?> Function(String fileName)? onOpenReport;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final typingOffset = skyTyping ? 1 : 0;

    final visible =
        messages.where((m) => !hiddenIds.contains(m.id)).toList();

    if (visible.isEmpty && !skyTyping) {
      return Center(
        child: Text(
          'No messages yet — say hi to Sky!',
          style: textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceSm,
      ),
      itemCount: visible.length + typingOffset,
      itemBuilder: (context, index) {
        if (skyTyping && index == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: AppTokens.spaceSm),
            child: AppTypingIndicator(),
          );
        }
        final message =
            visible[visible.length - 1 - (index - typingOffset)];
        final reportName = message.author == MessageAuthor.sky
            ? parseReportMarker(message.text)
            : null;
        return Padding(
          key: ValueKey(message.id),
          padding: const EdgeInsets.only(bottom: AppTokens.spaceSm),
          child: reportName != null
              ? AppFileCard(
                  fileName: reportName,
                  onOpen: onOpenReport == null
                      ? null
                      : () async {
                          final error = await onOpenReport!(reportName);
                          if (error != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error)),
                            );
                          }
                        },
                )
              : AppBubble(
                  text: message.text,
                  isMine: message.author == MessageAuthor.me,
                ),
        );
      },
    );
  }
}
