import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../shared/ui/sky_button.dart';
import '../../shared/ui/sky_icon.dart';
import '../../shared/ui/sky_markdown.dart';
import '../../theme/app_theme.dart';
import '../../theme/breakpoints.dart';
import 'format.dart';

/// Port of web `MessageList.tsx`.
class MessageList extends StatefulWidget {
  const MessageList({
    super.key,
    required this.messages,
    required this.isSending,
    this.busyActionId,
    this.onConfirmAction,
    this.onCancelAction,
  });

  final List<ChatMessage> messages;
  final bool isSending;
  final String? busyActionId;
  final Future<bool> Function(String id)? onConfirmAction;
  final Future<bool> Function(String id)? onCancelAction;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
  }

  @override
  void didUpdateWidget(MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldLast = oldWidget.messages.isEmpty
        ? ''
        : oldWidget.messages.last.text;
    final newLast = widget.messages.isEmpty ? '' : widget.messages.last.text;
    if (oldWidget.messages.length != widget.messages.length ||
        oldLast != newLast ||
        oldWidget.isSending != widget.isSending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  void _scrollToBottom() {
    if (!mounted || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    final target = position.maxScrollExtent;
    if ((position.pixels - target).abs() < 0.5) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scrollController.jumpTo(target);
      return;
    }
    unawaited(
      _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    return Semantics(
      key: const ValueKey('message-list'),
      label: 'Conversation',
      container: true,
      liveRegion: true,
      child: RawScrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        interactive: true,
        thickness: 6,
        radius: const Radius.circular(9999),
        thumbColor: colors.muted.withValues(alpha: 0.3),
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: EdgeInsets.only(
            left: isSm ? 24 : 16,
            right: isSm ? 24 : 16,
            top: isSm ? 32 : 24,
            bottom: isSm ? 48 : 40,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 768),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < widget.messages.length; i++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: i == widget.messages.length - 1 ? 0 : 24,
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(widget.messages[i].id),
                        child: _MessageEnter(
                          child: widget.messages[i].role == MessageRole.user
                              ? _UserMessage(message: widget.messages[i])
                              : _BotMessage(
                                  message: widget.messages[i],
                                  isSending: widget.isSending,
                                  busyActionId: widget.busyActionId,
                                  onConfirmAction: widget.onConfirmAction,
                                  onCancelAction: widget.onCancelAction,
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageEnter extends StatelessWidget {
  const _MessageEnter({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 220),
      curve: const Cubic(0.22, 1, 0.36, 1),
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 6 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class _UserMessage extends StatelessWidget {
  const _UserMessage({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    return LayoutBuilder(
      key: ValueKey('user-message-${message.id}'),
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth * (isSm ? 0.72 : 0.88);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Container(
                    key: ValueKey('user-bubble-${message.id}'),
                    padding: EdgeInsets.symmetric(
                      horizontal: isSm ? 20 : 16,
                      vertical: isSm ? 12 : 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(20),
                        topRight: Radius.circular(20),
                        bottomLeft: Radius.circular(20),
                        bottomRight: Radius.circular(6),
                      ),
                      boxShadow: colors.elevation1,
                    ),
                    child: Text(
                      message.text,
                      style: TextStyle(
                        fontSize: 0.9 * 16,
                        height: 1.65,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Padding(
                key: ValueKey('user-time-${message.id}'),
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  formatMessageTime(message.createdAt),
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: colors.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BotMessage extends StatelessWidget {
  const _BotMessage({
    required this.message,
    required this.isSending,
    required this.busyActionId,
    required this.onConfirmAction,
    required this.onCancelAction,
  });

  final ChatMessage message;
  final bool isSending;
  final String? busyActionId;
  final Future<bool> Function(String id)? onConfirmAction;
  final Future<bool> Function(String id)? onCancelAction;

  double _chWidth(BuildContext context) {
    final style = DefaultTextStyle.of(context).style
        .copyWith(fontSize: 0.93 * 16, height: 1.7, color: context.sky.ink);
    final painter = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final waiting = message.text.isEmpty && isSending;
    final actions = message.actions;
    return Row(
      key: ValueKey('bot-message-${message.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Container(
              key: ValueKey('bot-avatar-${message.id}'),
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surface3,
                shape: BoxShape.circle,
              ),
              child: SkyIcon(
                'sparkles',
                size: 14,
                strokeWidth: 2,
                color: colors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      messageAuthorLabel(MessageRole.bot),
                      key: ValueKey('bot-author-${message.id}'),
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w600,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatMessageTime(message.createdAt),
                      key: ValueKey('bot-time-${message.id}'),
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w400,
                        color: colors.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                if (waiting)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _WaitingDots(
                      key: ValueKey('bot-waiting-${message.id}'),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final maxWidth = math.min(
                          constraints.maxWidth,
                          _chWidth(context) * 68,
                        );
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            key: ValueKey('bot-body-${message.id}'),
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: SizedBox(
                              width: double.infinity,
                              child: SkyMarkdown(message.text),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < actions.length; i++)
                          Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                            child: _ActionRow(
                              action: actions[i],
                              busyActionId: busyActionId,
                              onConfirmAction: onConfirmAction,
                              onCancelAction: onCancelAction,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.action,
    required this.busyActionId,
    required this.onConfirmAction,
    required this.onCancelAction,
  });

  final PendingAction action;
  final String? busyActionId;
  final Future<bool> Function(String id)? onConfirmAction;
  final Future<bool> Function(String id)? onCancelAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    if (action.status != PendingActionStatus.pending) {
      final label = switch (action.status) {
        PendingActionStatus.confirmed => 'Confirmed',
        PendingActionStatus.cancelled => 'Cancelled',
        PendingActionStatus.expired => 'Expired',
        PendingActionStatus.failed => 'Failed',
        PendingActionStatus.pending => '',
      };
      return Text(
        label,
        key: ValueKey('action-status-${action.id}'),
        style: TextStyle(
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: colors.muted,
        ),
      );
    }
    final busy = busyActionId != null;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SkyButton(
          key: ValueKey('action-confirm-${action.id}'),
          variant: SkyButtonVariant.primary,
          size: SkyButtonSize.sm,
          label: busyActionId == action.id ? 'Working…' : 'Confirm',
          onPressed: busy
              ? null
              : () {
                  final callback = onConfirmAction;
                  if (callback != null) unawaited(callback(action.id));
                },
        ),
        SkyButton(
          key: ValueKey('action-cancel-${action.id}'),
          variant: SkyButtonVariant.ghost,
          size: SkyButtonSize.sm,
          label: 'Cancel',
          onPressed: busy
              ? null
              : () {
                  final callback = onCancelAction;
                  if (callback != null) unawaited(callback(action.id));
                },
        ),
      ],
    );
  }
}

class _WaitingDots extends StatefulWidget {
  const _WaitingDots({super.key});

  @override
  State<_WaitingDots> createState() => _WaitingDotsState();
}

class _WaitingDotsState extends State<_WaitingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _reduceMotion = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      _reduceMotion = true;
      _controller.stop();
    } else if (!_started || _reduceMotion) {
      _reduceMotion = false;
      _started = true;
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _dot(double opacity, double offsetY, Color color) {
    return Transform.translate(
      offset: Offset(0, offsetY),
      child: Opacity(
        opacity: opacity,
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    return Semantics(
      label: 'Waiting for Sky',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 20,
          child: _reduceMotion
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _dot(1, 0, colors.muted),
                    const SizedBox(width: 6),
                    _dot(1, 0, colors.muted),
                    const SizedBox(width: 6),
                    _dot(1, 0, colors.muted),
                  ],
                )
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final elapsedMs =
                        (_controller.lastElapsedDuration?.inMicroseconds ?? 0) /
                        1000.0;
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          _buildAnimatedDot(i, elapsedMs, colors.muted),
                        ],
                      ],
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _buildAnimatedDot(int index, double elapsedMs, Color color) {
    final local = elapsedMs - index * 160.0;
    if (local < 0) return _dot(1, 0, color);
    final phase = (local % 1100.0) / 1100.0;
    double opacity;
    double offsetY;
    if (phase <= 0.4) {
      final t = Curves.easeInOut.transform(phase / 0.4);
      opacity = 0.25 + 0.75 * t;
      offsetY = -3 * t;
    } else if (phase <= 0.8) {
      final t = Curves.easeInOut.transform((phase - 0.4) / 0.4);
      opacity = 1 - 0.75 * t;
      offsetY = -3 * (1 - t);
    } else {
      opacity = 0.25;
      offsetY = 0;
    }
    return _dot(opacity, offsetY, color);
  }
}
