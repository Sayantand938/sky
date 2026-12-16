import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

enum SkyButtonVariant { primary, secondary, ghost }

enum SkyButtonSize { md, sm, icon, iconSm }

enum SkyButtonShape { pill, soft }

/// Port of web `Button.tsx`: the one button primitive in Sky.
class SkyButton extends StatefulWidget {
  const SkyButton({
    super.key,
    required this.onPressed,
    this.variant = SkyButtonVariant.secondary,
    this.size = SkyButtonSize.md,
    this.shape = SkyButtonShape.pill,
    this.child,
    this.label,
    this.semanticLabel,
    this.autofocus = false,
  }) : assert(child != null || label != null);

  /// Null disables the button.
  final VoidCallback? onPressed;
  final SkyButtonVariant variant;
  final SkyButtonSize size;
  final SkyButtonShape shape;
  final Widget? child;
  final String? label;
  final String? semanticLabel;
  final bool autofocus;

  @override
  State<SkyButton> createState() => _SkyButtonState();
}

class _SkyButtonState extends State<SkyButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focusVisible = false;

  bool get _enabled => widget.onPressed != null;

  void _setHovered(bool value) {
    if (_hovered != value) setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final enabled = _enabled;
    final isIcon = widget.size == SkyButtonSize.icon ||
        widget.size == SkyButtonSize.iconSm;

    final double height;
    final double horizontalPadding;
    final double fontSize;
    switch (widget.size) {
      case SkyButtonSize.md:
        height = 44;
        horizontalPadding = 20;
        fontSize = 0.82 * 16;
      case SkyButtonSize.sm:
        height = 40;
        horizontalPadding = 16;
        fontSize = 12;
      case SkyButtonSize.icon:
        height = 36;
        horizontalPadding = 0;
        fontSize = 16;
      case SkyButtonSize.iconSm:
        height = 44;
        horizontalPadding = 0;
        fontSize = 16;
    }

    final hover = _hovered && enabled;
    final Color background;
    final Color foreground;
    switch (widget.variant) {
      case SkyButtonVariant.primary:
        background = hover ? colors.primaryHover : colors.primary;
        foreground = colors.onPrimary;
      case SkyButtonVariant.secondary:
        background = hover ? colors.surface3Hover : colors.surface3;
        foreground = colors.ink;
      case SkyButtonVariant.ghost:
        background = hover
            ? colors.ink.withValues(alpha: 0.06)
            : colors.ink.withValues(alpha: 0.0);
        foreground = hover ? colors.ink : colors.muted;
    }

    final hasShadow = enabled && widget.variant != SkyButtonVariant.ghost;
    final shadows = hasShadow ? colors.elevation1 : null;
    final radius = widget.shape == SkyButtonShape.pill ? 999.0 : 8.0;
    final isPressed = enabled && _pressed;

    final child = DefaultTextStyle.of(context).style.merge(
          TextStyle(
            color: foreground,
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
          ),
        );

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.child != null) widget.child!,
        if (widget.child != null && widget.label != null)
          const SizedBox(width: 8),
        if (widget.label != null)
          Text(
            widget.label!,
            maxLines: 1,
            softWrap: false,
            style: child,
          ),
      ],
    );

    Widget visual = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        onTapDown: enabled ? (_) => _setPressed(true) : null,
        onTapUp: enabled ? (_) => _setPressed(false) : null,
        onTapCancel: enabled ? () => _setPressed(false) : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          curve: Curves.ease,
          opacity: enabled ? 1 : 0.4,
          child: AnimatedScale(
            scale: isPressed ? 0.98 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: const Cubic(0.2, 0, 0, 1),
            child: CustomPaint(
              foregroundPainter: _FocusRingPainter(
                visible: _focusVisible && enabled,
                color: colors.ink,
                radius: radius,
              ),
              child: IntrinsicWidth(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  curve: Curves.ease,
                  constraints: isIcon
                      ? BoxConstraints.tightFor(
                          width: height,
                          height: height,
                        )
                      : BoxConstraints(minHeight: height),
                  padding: isIcon
                      ? EdgeInsets.zero
                      : EdgeInsets.symmetric(horizontal: horizontalPadding),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: shadows,
                  ),
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 150),
                    curve: Curves.ease,
                    style: child,
                    child: IconTheme(
                      data: IconThemeData(color: foreground, size: fontSize),
                      child: row,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    visual = FocusableActionDetector(
      enabled: enabled,
      autofocus: widget.autofocus,
      onShowFocusHighlight: (value) {
        if (_focusVisible != value) setState(() => _focusVisible = value);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (intent) {
            widget.onPressed?.call();
            return null;
          },
        ),
      },
      child: visual,
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.semanticLabel ??
          (widget.child == null ? widget.label : null),
      child: visual,
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({
    required this.visible,
    required this.color,
    required this.radius,
  });

  final bool visible;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible) return;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height).inflate(3);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) =>
      oldDelegate.visible != visible ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius;
}
