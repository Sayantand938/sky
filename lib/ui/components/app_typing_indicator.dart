import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Kit typing indicator — three dots pulsing in sequence inside a
/// received-bubble-shaped surface.
///
/// Pure pixels + animation; the parent owns when it is shown (the
/// primitive stays controlled, per lib/ui/primitives/ rules). Colors
/// from the ambient [ColorScheme], geometry from [AppTokens].
class AppTypingIndicator extends StatefulWidget {
  const AppTypingIndicator({super.key});

  @override
  State<AppTypingIndicator> createState() => _AppTypingIndicatorState();
}

class _AppTypingIndicatorState extends State<AppTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppTokens.durationTyping,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(AppTokens.radiusXl),
            topRight: Radius.circular(AppTokens.radiusXl),
            bottomLeft: Radius.circular(AppTokens.radiusSm),
            bottomRight: Radius.circular(AppTokens.radiusXl),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.spaceMd,
            vertical: AppTokens.spaceMd,
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++) _buildDot(i, _controller.value),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDot(int index, double t) {
    // Each dot pulses in its own slice of the cycle.
    final start = index * 0.2;
    final local = ((t - start) / 0.6).clamp(0.0, 1.0);
    final opacity = 0.3 + 0.7 * Curves.easeInOut.transform(local);
    return Padding(
      padding: EdgeInsets.only(
        right: index == 2 ? 0 : AppTokens.spaceXs,
      ),
      child: Opacity(
        opacity: opacity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            shape: BoxShape.circle,
          ),
          child: const SizedBox(
            width: AppTokens.typingDotSize,
            height: AppTokens.typingDotSize,
          ),
        ),
      ),
    );
  }
}
