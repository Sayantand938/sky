import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Kit chat bubble — a styled message surface.
///
/// Not interactive, so no behavior widget is needed beyond text
/// semantics. Colors come from the ambient [ColorScheme] (mine:
/// primary tonal, theirs: surface container); all geometry comes from
/// [AppTokens]. The corner nearest the sender's side stays tight —
/// the bubble "tail".
class AppBubble extends StatelessWidget {
  const AppBubble({
    super.key,
    required this.text,
    required this.isMine,
  });

  final String text;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final background = isMine
        ? scheme.primary
        : scheme.surfaceContainerHighest;
    final foreground = isMine ? scheme.onPrimary : scheme.onSurface;
    final tight = Radius.circular(AppTokens.radiusSm);
    final round = Radius.circular(AppTokens.radiusXl);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.sizeOf(context).width *
              AppTokens.bubbleMaxWidthFactor,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.only(
              topLeft: round,
              topRight: round,
              bottomLeft: isMine ? round : tight,
              bottomRight: isMine ? tight : round,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.spaceMd,
              vertical: AppTokens.spaceSm,
            ),
            child: Text(
              text,
              style: textTheme.bodyLarge?.copyWith(color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}
