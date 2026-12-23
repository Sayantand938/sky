import 'package:material_ui/material_ui.dart';

/// Design tokens — the single source of truth for style constants.
///
/// Colors come from the ambient [ColorScheme] (see
/// lib/theme/app_theme.dart); everything geometric lives here so
/// feature screens never hardcode magic numbers (AGENTS.md rule 5).
///
/// The chosen theme is Material 3 (tonal, rounded) — this file carries
/// the geometry that theme needs: bubble radii, the composer's fully
/// rounded field, typing-indicator dots, touch-target minimums.
abstract final class AppTokens {
  /// Spacing scale.
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 16;
  static const double spaceLg = 24;

  /// Corner radii.
  static const double radiusSm = 4;
  static const double radiusMd = 8;
  static const double radiusLg = 12;
  static const double radiusXl = 20;

  /// Fully rounded (composer field, M3 search-bar shape).
  static const double radiusFull = 28;

  /// Chat bubble max width, as a fraction of the screen width.
  static const double bubbleMaxWidthFactor = 0.75;

  /// Typing indicator dot diameter.
  static const double typingDotSize = 8;

  /// Minimum touch target side (accessibility, 44pt+ guideline).
  static const double touchTargetMin = 48;

  /// Motion durations.
  static const Duration durationFast = Duration(milliseconds: 120);
  static const Duration durationBase = Duration(milliseconds: 200);
  static const Duration durationTyping = Duration(milliseconds: 1200);

  /// Border widths.
  static const double borderThin = 1;
  static const double borderHeavy = 2;
}
