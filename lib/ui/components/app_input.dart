import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Kit text input — the message composer field.
///
/// Material owns behavior (editing, IME, selection, semantics); the
/// kit owns pixels: an M3 filled field, geometry from [AppTokens],
/// colors from the ambient [ColorScheme].
///
/// The field is fully rounded by default; pass [borderRadius] for a
/// squarer variant. Capabilities live here in the kit (AGENTS.md
/// rule 6) — e.g. [focusNode] lets a screen keep editing focus after
/// sending, for continuous chatting.
class AppInput extends StatelessWidget {
  const AppInput({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.onSubmitted,
    this.textInputAction,
    this.enabled = true,
    this.borderRadius,
    this.obscureText = false,
    this.suffixIcon,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final bool enabled;

  /// Corner radius of the field. When null, the fully-rounded M3
  /// shape ([AppTokens.radiusFull]) is used.
  final double? borderRadius;

  /// Obscures the text (API keys and other secrets).
  final bool obscureText;

  /// Optional trailing widget inside the field — e.g. a show/hide
  /// toggle for an obscured input.
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(borderRadius ?? AppTokens.radiusFull),
      borderSide: BorderSide.none,
    );
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      obscureText: obscureText,
      textInputAction: textInputAction,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        hintText: hintText,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTokens.spaceMd,
          vertical: AppTokens.spaceMd,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(
            color: scheme.primary,
            width: AppTokens.borderHeavy,
          ),
        ),
      ),
    );
  }
}
