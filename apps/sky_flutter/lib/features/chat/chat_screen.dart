import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../shared/ui/sky_brand_badge.dart';
import '../../shared/ui/sky_button.dart';
import '../../shared/ui/sky_icon.dart';
import '../../shared/ui/sky_material_surface.dart';
import '../../theme/app_theme.dart';
import '../../theme/breakpoints.dart';
import 'composer.dart';
import 'format.dart';
import 'message_list.dart';

/// Web `ChatScreenProps`, field for field.
class ChatScreen extends StatelessWidget {
  const ChatScreen({
    super.key,
    required this.isLoading,
    required this.loadError,
    required this.onRetry,
    required this.messages,
    required this.totalMessages,
    required this.contract,
    required this.isSending,
    required this.sendError,
    required this.busyActionId,
    required this.onConfirmAction,
    required this.onCancelAction,
    required this.onSend,
    required this.onNew,
    required this.onOpenSettings,
  });

  final bool isLoading;
  final String? loadError;
  final VoidCallback onRetry;
  final List<ChatMessage> messages;
  final int totalMessages;
  final ChatContract? contract;
  final bool isSending;
  final ApiFailure? sendError;
  final String? busyActionId;
  final Future<bool> Function(String id) onConfirmAction;
  final Future<bool> Function(String id) onCancelAction;
  final Future<bool> Function(String text) onSend;
  final Future<bool> Function() onNew;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final isSm = context.atLeast(Breakpoints.sm);
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    return SkyMaterialSurface(
      key: const ValueKey('chat-surface'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            isLoading: isLoading,
            offline: loadError != null,
            totalMessages: totalMessages,
            isSending: isSending,
            visibleMessageCount: messages.length,
            onOpenSettings: onOpenSettings,
          ),
          Expanded(
            child: _ChatBody(
              isLoading: isLoading,
              loadError: loadError,
              onRetry: onRetry,
              messages: messages,
              isSending: isSending,
              busyActionId: busyActionId,
              onConfirmAction: onConfirmAction,
              onCancelAction: onCancelAction,
              onSend: onSend,
            ),
          ),
          Padding(
            key: const ValueKey('footer'),
            padding: EdgeInsets.only(
              left: isSm ? 24 : 16,
              right: isSm ? 24 : 16,
              top: isSm ? 12 : 8,
              bottom: math.max(isSm ? 20.0 : 12.0, safeBottom),
            ),
            child: Composer(
              maxLength: contract?.textMaxLength,
              isSending: isSending,
              disabled: isLoading || loadError != null,
              error: sendError,
              onSend: onSend,
              onNew: onNew,
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.isLoading,
    required this.offline,
    required this.totalMessages,
    required this.isSending,
    required this.visibleMessageCount,
    required this.onOpenSettings,
  });

  final bool isLoading;
  final bool offline;
  final int totalMessages;
  final bool isSending;

  /// Length of the visible message list, including optimistic bubbles.
  final int visibleMessageCount;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    final topInset = MediaQuery.paddingOf(context).top;
    // The loaded state has no connectivity probe behind it (it only
    // means the conversation loaded); the parity-matching word is
    // 'Online', and the semantics label spells out 'Sky is ready'.
    final connection = isLoading
        ? 'Connecting…'
        : offline
        ? 'Offline'
        : 'Online';
    final statusLabel = isLoading
        ? 'Connecting to Sky'
        : offline
        ? 'Sky is offline'
        : 'Sky is ready';
    // totalMessages counts persisted messages only. While sending, the
    // visible list also holds the optimistic user bubble (plus its reply
    // placeholder), so count that user bubble until it persists.
    final pendingUser = isSending && visibleMessageCount > totalMessages
        ? 1
        : 0;
    final countLabel = isLoading
        ? 'Loading'
        : offline
        ? 'Offline'
        : messageCountLabel(totalMessages + pendingUser);
    final dotColor = isLoading
        ? colors.muted
        : offline
        ? Colors.transparent
        : colors.ok;
    final dotBorder = !isLoading && offline
        ? Border.all(color: colors.ink, width: 1)
        : null;

    return Container(
      key: const ValueKey('header'),
      foregroundDecoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: colors.line.withValues(alpha: 0.7),
            width: 1,
          ),
        ),
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            color: colors.canvas.withValues(alpha: 0.8),
            padding: EdgeInsets.only(
              top: topInset,
              left: isSm ? 24 : 16,
              right: isSm ? 24 : 16,
            ),
            child: SizedBox(
              height: 65,
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  height: 64,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 768),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: const SkyBrandBadge(
                              key: ValueKey('header-brand'),
                              size: 36,
                              logoSize: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: IntrinsicWidth(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Sky',
                                      key: const ValueKey('header-title'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 16,
                                        height: 1,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -0.16,
                                        color: colors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Semantics(
                                      container: true,
                                      label: statusLabel,
                                      child: ExcludeSemantics(
                                        child: Row(
                                          key: const ValueKey('header-status'),
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ExcludeSemantics(
                                              child: Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: dotColor,
                                                  border: dotBorder,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              connection,
                                              style: TextStyle(
                                                fontSize: 12,
                                                height: 1,
                                                fontWeight: FontWeight.w500,
                                                color: colors.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                key: const ValueKey('header-count'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface2,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: colors.line,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  countLabel,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 16 / 12,
                                    fontWeight: FontWeight.w500,
                                    color: colors.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              SkyButton(
                                key: const ValueKey('header-settings'),
                                variant: SkyButtonVariant.ghost,
                                size: SkyButtonSize.iconSm,
                                semanticLabel: 'Open settings',
                                onPressed: onOpenSettings,
                                child: const SkyIcon(
                                  'settings',
                                  size: 18,
                                  strokeWidth: 1.9,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatBody extends StatelessWidget {
  const _ChatBody({
    required this.isLoading,
    required this.loadError,
    required this.onRetry,
    required this.messages,
    required this.isSending,
    required this.busyActionId,
    required this.onConfirmAction,
    required this.onCancelAction,
    required this.onSend,
  });

  final bool isLoading;
  final String? loadError;
  final VoidCallback onRetry;
  final List<ChatMessage> messages;
  final bool isSending;
  final String? busyActionId;
  final Future<bool> Function(String id) onConfirmAction;
  final Future<bool> Function(String id) onCancelAction;
  final Future<bool> Function(String text) onSend;

  @override
  Widget build(BuildContext context) {
    if (loadError != null) {
      return Semantics(
        liveRegion: true,
        child: _CenteredScroll(
          key: const ValueKey('chat-offline'),
          child: _OfflineState(message: loadError!, onRetry: onRetry),
        ),
      );
    }
    if (isLoading) return const _LoadingSkeleton();
    if (messages.isEmpty) {
      final emptyGroup = _EmptyState(
        isSending: isSending,
        onSendHello: () => onSend('hello'),
      );
      final examples = _ExamplesBlock(
        isSending: isSending,
        onSendExample: onSend,
      );
      return LayoutBuilder(
        builder: (context, constraints) {
          // Short windows: flow the examples under the group inside the
          // scroll area so they cannot cover Say hello. Tall windows:
          // anchor them above the composer as an overlay, which keeps
          // the centered group's parity landmarks pixel-identical.
          if (constraints.maxHeight < 640) {
            return _CenteredScroll(
              key: const ValueKey('chat-empty'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [emptyGroup, const SizedBox(height: 16), examples],
              ),
            );
          }
          return Stack(
            children: [
              _CenteredScroll(
                key: const ValueKey('chat-empty'),
                child: emptyGroup,
              ),
              Positioned(
                left: 24,
                right: 24,
                bottom: 24,
                child: Align(alignment: Alignment.center, child: examples),
              ),
            ],
          );
        },
      );
    }
    return MessageList(
      messages: messages,
      isSending: isSending,
      busyActionId: busyActionId,
      onConfirmAction: onConfirmAction,
      onCancelAction: onCancelAction,
    );
  }
}

class _CenteredScroll extends StatefulWidget {
  const _CenteredScroll({super.key, required this.child});

  final Widget child;

  @override
  State<_CenteredScroll> createState() => _CenteredScrollState();
}

class _CenteredScrollState extends State<_CenteredScroll> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    return LayoutBuilder(
      builder: (context, constraints) {
        final minHeight = math.max(0.0, constraints.maxHeight - 80);
        return RawScrollbar(
          controller: _scrollController,
          thumbVisibility: true,
          interactive: true,
          thickness: 6,
          radius: const Radius.circular(9999),
          thumbColor: colors.muted.withValues(alpha: 0.3),
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Center(child: widget.child),
            ),
          ),
        );
      },
    );
  }
}

class _OfflineState extends StatelessWidget {
  const _OfflineState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surface2,
            shape: BoxShape.circle,
            border: Border.all(color: colors.line, width: 1),
          ),
          child: SkyIcon(
            'wifi-off',
            size: 22,
            strokeWidth: 1.8,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Sky is offline.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            height: 1.3333,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.48,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.625, color: colors.muted),
          ),
        ),
        const SizedBox(height: 24),
        SkyButton(
          variant: SkyButtonVariant.primary,
          label: 'Retry',
          onPressed: onRetry,
          child: const SkyIcon('rotate-cw', size: 14, strokeWidth: 2.2),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.isSending, required this.onSendHello});

  final bool isSending;
  final Future<bool> Function() onSendHello;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: const SkyBrandBadge(
            key: ValueKey('chat-empty-logo'),
            size: 56,
            logoSize: 32,
            elevation: 2,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'No messages yet.',
          key: const ValueKey('chat-empty-title'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: isSm ? 28 : 24,
            height: 1.3333,
            fontWeight: FontWeight.w600,
            letterSpacing: isSm ? -0.56 : -0.48,
            color: colors.ink,
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: Text(
            'Ask Sky anything to get started.',
            key: const ValueKey('chat-empty-body'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.625, color: colors.muted),
          ),
        ),
        const SizedBox(height: 24),
        SkyButton(
          key: const ValueKey('chat-empty-say-hello'),
          variant: SkyButtonVariant.primary,
          label: isSending ? 'Sending…' : 'Say hello',
          onPressed: isSending ? null : () => unawaited(onSendHello()),
        ),
      ],
    );
  }
}

/// Read-only example prompts anchored above the composer in the empty
/// state, so a first-run user can see what Sky does (ledger, sessions,
/// summaries) without guessing. A sibling overlay of the centered
/// scroll area, keeping the empty-state parity landmarks unchanged.
class _ExamplesBlock extends StatelessWidget {
  const _ExamplesBlock({required this.isSending, required this.onSendExample});

  final bool isSending;
  final Future<bool> Function(String text) onSendExample;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    // Read-only prompts a first-run user can tap to see what Sky does.
    const examples = <String>[
      'Show spending by category',
      'Summarize my money this month',
      'What can you track for me?',
    ];
    Widget exampleButton(int index) => SkyButton(
      key: ValueKey('chat-empty-example-${index + 1}'),
      variant: SkyButtonVariant.secondary,
      label: examples[index],
      onPressed: isSending
          ? null
          : () => unawaited(onSendExample(examples[index])),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 384),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          exampleButton(0),
          const SizedBox(height: 8),
          exampleButton(1),
          const SizedBox(height: 8),
          exampleButton(2),
          const SizedBox(height: 16),
          Text(
            '/new starts a fresh chat',
            key: const ValueKey('chat-empty-new-command-hint'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.5, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    return Semantics(
      key: const ValueKey('chat-loading'),
      label: 'Loading conversation',
      container: true,
      child: ClipRect(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSm ? 24 : 16,
            vertical: isSm ? 32 : 24,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 768),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final bubbleColor = colors.ink.withValues(alpha: 0.08);
                  final radius = const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(6),
                  );
                  Widget userSkeleton(double factor) => Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      _Pulse(
                        child: Container(
                          width: width * factor,
                          height: 48,
                          decoration: BoxDecoration(
                            color: bubbleColor,
                            borderRadius: radius,
                          ),
                        ),
                      ),
                    ],
                  );
                  Widget botSkeleton(double barWidth) => Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Pulse(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: bubbleColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _Pulse(
                              child: Container(
                                width: 64,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: colors.ink.withValues(alpha: 0.07),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _Pulse(
                              child: Container(
                                width: barWidth,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: colors.ink.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      userSkeleton(isSm ? 0.25 : 1 / 3),
                      const SizedBox(height: 24),
                      botSkeleton(176),
                      const SizedBox(height: 24),
                      userSkeleton(isSm ? 1 / 3 : 0.4),
                      const SizedBox(height: 24),
                      botSkeleton(224),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});

  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  bool _animating = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      if (_animating) {
        _animating = false;
        _controller.stop();
      }
      _controller.value = 0;
    } else if (!_animating) {
      _animating = true;
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Opacity(opacity: 1 - 0.55 * t, child: child);
      },
      child: widget.child,
    );
  }
}
