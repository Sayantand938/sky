import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Example kit component — restyle or delete freely; it exists to
/// show the pattern:
///
/// - Material owns behavior (tap, disabled state, semantics)
/// - the kit owns pixels (tokens in, no magic numbers)
/// - feature screens import this instead of a raw `FilledButton`
///
/// When the project's chosen theme needs custom physics (hover
/// lifts, hard shadows, focus rings…), add a primitive under
/// lib/ui/primitives/ and rebuild this component on it — screens
/// using `AppButton` don't change.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd,
          vertical: AppTokens.spaceSm,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
      ),
      child: Text(label),
    );
  }
}
