import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        LogicalKeyboardKey,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent;
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../shared/ui/sky_button.dart';
import '../../shared/ui/sky_icon.dart';
import '../../theme/app_theme.dart';
import 'clear_chat_dialog.dart';

const _newChatCommand = '/new';

/// Port of web `Composer.tsx`.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.maxLength,
    required this.isSending,
    required this.disabled,
    required this.error,
    required this.onSend,
    required this.onNew,
  });

  final int? maxLength;
  final bool isSending;
  final bool disabled;
  final ApiFailure? error;
  final Future<bool> Function(String text) onSend;
  final Future<bool> Function() onNew;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final TextEditingController _draft = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _shellFocused = false;
  bool _shouldRefocus = false;
  bool _submitting = false;
  bool _isEmpty = true;
  ApiFailure? _dismissedError;

  bool get _unavailable => widget.disabled || widget.isSending;
  bool get _fieldDisabled => widget.disabled;

  @override
  void initState() {
    super.initState();
    _draft.addListener(_onDraftChanged);
    if (widget.error?.field == 'text') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldError = oldWidget.error;
    final newError = widget.error;
    final textInvalid = newError?.field == 'text';
    final oldTextInvalid = oldError?.field == 'text';
    if (textInvalid &&
        (!oldTextInvalid || oldError?.message != newError?.message)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
    if (!identical(newError, oldError)) {
      _dismissedError = null;
    }
    final wasUnavailable = oldWidget.disabled || oldWidget.isSending;
    final nowUnavailable = _unavailable;
    if (!nowUnavailable && wasUnavailable) {
      _flushRefocus();
    }
    final sendingFinished = oldWidget.isSending && !widget.isSending;
    final enablingFinished = oldWidget.disabled && !widget.disabled;
    if ((sendingFinished || enablingFinished) && !widget.disabled) {
      _scheduleFocus();
    }
  }

  void _scheduleFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _flushRefocus() {
    if (!_shouldRefocus || _unavailable) return;
    _shouldRefocus = false;
    _scheduleFocus();
  }

  void _onDraftChanged() {
    final isEmpty = _draft.text.isEmpty;
    if (isEmpty != _isEmpty && mounted) {
      setState(() => _isEmpty = isEmpty);
    }
  }

  void _onTextChanged(String value) {
    if (value.isNotEmpty &&
        widget.error != null &&
        !identical(widget.error, _dismissedError)) {
      setState(() => _dismissedError = widget.error);
    }
  }

  Future<void> _submit() async {
    if (_unavailable || _submitting) return;
    _dismissedError = null;
    _submitting = true;
    try {
      if (_draft.text.trim() == _newChatCommand) {
        final confirmed = await confirmClearChat(context);
        if (!mounted) return;
        if (!confirmed) {
          _focusNode.requestFocus();
          return;
        }
        final cleared = await widget.onNew();
        if (!mounted) return;
        if (cleared) {
          _draft.clear();
          _shouldRefocus = true;
        }
        return;
      }
      final outgoing = _draft.text;
      _draft.clear();
      final sent = await widget.onSend(outgoing);
      if (!mounted) return;
      if (!sent && _draft.text.isEmpty) {
        _draft.value = TextEditingValue(
          text: outgoing,
          selection: TextSelection.collapsed(offset: outgoing.length),
        );
      }
      _shouldRefocus = true;
      _flushRefocus();
    } finally {
      _submitting = false;
    }
  }

  KeyEventResult _onTextFieldKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      final key = event.logicalKey;
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.numpadEnter) {
        final composing = _draft.value.composing.isValid;
        if (!HardwareKeyboard.instance.isShiftPressed && !composing) {
          unawaited(_submit());
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _draft.removeListener(_onDraftChanged);
    _draft.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final unavailable = _unavailable;
    final fieldDisabled = _fieldDisabled;
    final rawError = widget.error;
    final error = identical(rawError, _dismissedError) ? null : rawError;
    final invalid = error?.field == 'text';
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final textStyle = TextStyle(
      fontSize: 0.93 * 16,
      height: 1.625,
      color: colors.ink,
    );
    final hintStyle = textStyle.copyWith(color: colors.muted);

    final field = Focus(
      canRequestFocus: false,
      onKeyEvent: _onTextFieldKey,
      child: ConstrainedBox(
        key: const ValueKey('composer-input'),
        constraints: const BoxConstraints(minHeight: 36, maxHeight: 160),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Material(
            type: MaterialType.transparency,
            child: Opacity(
              opacity: fieldDisabled ? 0.6 : 1,
              child: TextField(
                controller: _draft,
                focusNode: _focusNode,
                autofocus: true,
                onChanged: _onTextChanged,
                enabled: !fieldDisabled,
                maxLines: null,
                minLines: 1,
                maxLength: widget.maxLength,
                buildCounter: (
                  BuildContext context, {
                  required int currentLength,
                  required bool isFocused,
                  int? maxLength,
                }) => null,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                cursorColor: colors.ink,
                style: textStyle,
                decoration: InputDecoration.collapsed(
                  hintText: 'Message Sky…',
                  hintStyle: hintStyle,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final shell = AnimatedContainer(
      key: const ValueKey('composer-shell'),
      duration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: const Cubic(0.2, 0, 0, 1),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(8),
        boxShadow: _shellFocused ? colors.composerFocus : colors.elevation3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: field),
              const SizedBox(width: 8),
              Opacity(
                opacity: !unavailable && _isEmpty ? 0.4 : 1,
                child: SkyButton(
                  key: const ValueKey('composer-send'),
                  variant: SkyButtonVariant.primary,
                  size: SkyButtonSize.icon,
                  shape: SkyButtonShape.soft,
                  semanticLabel: 'Send message',
                  onPressed: unavailable ? null : () => unawaited(_submit()),
                  child: const SkyIcon('send', size: 16, strokeWidth: 2.2),
                ),
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                top: 4,
                bottom: 2,
              ),
              child: Semantics(
                key: const ValueKey('composer-error'),
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: SkyIcon(
                        'circle-alert',
                        size: 14,
                        strokeWidth: 2.2,
                        color: colors.ink,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        error.message,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          fontWeight: FontWeight.w600,
                          color: colors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    final outlined = Focus(
      canRequestFocus: false,
      onFocusChange: (hasFocus) {
        if (_shellFocused != hasFocus && mounted) {
          setState(() => _shellFocused = hasFocus);
        }
      },
      child: CustomPaint(
        foregroundPainter: _ComposerOutlinePainter(
          visible: _shellFocused || invalid,
          dashed: invalid,
          color: colors.ink,
        ),
        child: shell,
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: Opacity(opacity: fieldDisabled ? 0.8 : 1, child: outlined),
      ),
    );
  }
}

class _ComposerOutlinePainter extends CustomPainter {
  const _ComposerOutlinePainter({
    required this.visible,
    required this.dashed,
    required this.color,
  });

  final bool visible;
  final bool dashed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height).inflate(3);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(11));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    if (!dashed) {
      canvas.drawRRect(rrect, paint);
      return;
    }
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + 4, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += 8;
      }
    }
  }

  @override
  bool shouldRepaint(_ComposerOutlinePainter oldDelegate) =>
      oldDelegate.visible != visible ||
      oldDelegate.dashed != dashed ||
      oldDelegate.color != color;
}
