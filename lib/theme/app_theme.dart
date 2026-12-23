import 'package:material_ui/material_ui.dart';

/// The app's selectable theme presets.
///
/// Each preset is an M3 **seed color** — the full tonal [ColorScheme]
/// (light and dark) is generated from it by [buildAppTheme]. Chosen
/// in Settings; owned by SkyApp and passed down by constructor.
enum AppThemePreset {
  /// The default — sky blue, fitting for an app named Sky.
  sky('Sky', 0xFF00639B),

  /// Green tonal palette.
  forest('Forest', 0xFF386A20),

  /// Warm amber tonal palette.
  sunset('Sunset', 0xFF7D5700);

  const AppThemePreset(this.label, this.seedColorValue);

  /// Display name in the settings theme picker.
  final String label;

  /// Seed color as a 32-bit ARGB value.
  final int seedColorValue;

  /// The preset's M3 seed color.
  Color get seedColor => Color(seedColorValue);
}

/// The project's chosen visual theme: **Material 3** — tonal,
/// rounded — set in **JetBrains Mono** (bundled in `fonts/`,
/// declared in `pubspec.yaml`), generated from the selected
/// [AppThemePreset] seed.
///
/// The theme lives in exactly two places:
///
/// - **here** — the [ColorScheme] roles, typography and component
///   theme defaults
/// - **lib/ui/tokens.dart** — every geometric style constant
///
/// Pixels are built on top in `lib/ui/components/` — screens never
/// carry style of their own (AGENTS.md rule 5).
const String appFontFamily = 'JetBrains Mono';

ThemeData buildAppTheme(
  Brightness brightness, {
  AppThemePreset preset = AppThemePreset.sky,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: preset.seedColor,
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: appFontFamily,
    scaffoldBackgroundColor: scheme.surfaceContainerLow,
    // AGENTS.md rule 7 (reverse): this theme wants M3 ripples, so the
    // splash factory is set deliberately at the root rather than
    // leaking through defaults. Kit components repeat it at widget
    // level in their styleFrom() calls.
    splashFactory: InkRipple.splashFactory,
  );
}
