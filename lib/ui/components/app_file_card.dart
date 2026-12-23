import 'package:material_ui/material_ui.dart';

import '../tokens.dart';
import 'app_button.dart';

/// Kit file card — a chat surface for a file Sky sent (an HTML
/// report), with an Open action.
///
/// Domain-free: the feature screen decides what the file is and what
/// opening it does (via [onOpen]); the kit owns only the pixels —
/// colors from the ambient [ColorScheme], geometry from [AppTokens].
/// When [onOpen] is null the Open button is disabled.
class AppFileCard extends StatelessWidget {
  const AppFileCard({
    super.key,
    required this.fileName,
    required this.onOpen,
  });

  /// The file name shown on the card, e.g. `december-money.html`.
  final String fileName;

  /// Called when the user taps Open. Null disables the button.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth:
              MediaQuery.sizeOf(context).width *
                  AppTokens.bubbleMaxWidthFactor,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(
              color: scheme.outlineVariant,
              width: AppTokens.borderThin,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.spaceMd),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.description,
                  color: scheme.primary,
                  size: AppTokens.touchTargetMin / 2,
                ),
                const SizedBox(width: AppTokens.spaceSm),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        fileName,
                        style: textTheme.titleSmall?.copyWith(
                          color: scheme.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'HTML report — opens in your browser',
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppTokens.spaceSm),
                AppButton(label: 'Open', onPressed: onOpen),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
