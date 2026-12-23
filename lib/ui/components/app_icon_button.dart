import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Kit icon button — M3 icon button (send, settings, …).
///
/// Material owns the tap, disabled state and semantics; the kit owns
/// pixels (touch-target minimum from [AppTokens]) and sets the splash
/// factory deliberately at widget level (AGENTS.md rule 7).
///
/// Two variants: the filled M3 button (default) and the standard
/// non-filled one for header actions — pass `filled: false`. Pass
/// [borderRadius] for a rounded-square shape instead of the M3
/// circle. Capabilities live here in the kit (AGENTS.md rule 6) —
/// screens never hand-roll button shapes.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.borderRadius,
    this.filled = true,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  /// Corner radius for a rounded-square button. When null, the M3
  /// default circle is used.
  final double? borderRadius;

  /// When false, renders the standard (non-filled) M3 icon button.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final style = IconButton.styleFrom(
      minimumSize: const Size(
        AppTokens.touchTargetMin,
        AppTokens.touchTargetMin,
      ),
      splashFactory: InkRipple.splashFactory,
      shape: borderRadius == null
          ? null
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(borderRadius!),
            ),
    );
    final child = Icon(icon);
    return filled
        ? IconButton.filled(
            onPressed: onPressed,
            tooltip: tooltip,
            icon: child,
            style: style,
          )
        : IconButton(
            onPressed: onPressed,
            tooltip: tooltip,
            icon: child,
            style: style,
          );
  }
}
