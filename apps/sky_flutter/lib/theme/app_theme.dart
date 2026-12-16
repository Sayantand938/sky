import 'package:material_ui/material_ui.dart';

import 'theme_preference.dart';
import 'tokens.g.dart';

/// Token class generated from `design/tokens.json` by `tool/gen-tokens.mjs`.
typedef SkyColors = AppColors;

extension SkyThemeContext on BuildContext {
  /// The active [AppColors] token set.
  SkyColors get sky => Theme.of(this).extension<SkyColors>()!;
}

/// Resolves the backend `system/light/dark` preference + platform brightness.
SkyColors resolveSkyColors(
  ThemePreference preference,
  Brightness platformBrightness,
) =>
    switch (preference) {
      ThemePreference.light => AppColors.light,
      ThemePreference.dark => AppColors.dark,
      ThemePreference.system => platformBrightness == Brightness.light
          ? AppColors.light
          : AppColors.dark,
    };

/// Material app theme mode matching the stored preference.
ThemeMode skyThemeMode(ThemePreference preference) => switch (preference) {
      ThemePreference.system => ThemeMode.system,
      ThemePreference.light => ThemeMode.light,
      ThemePreference.dark => ThemeMode.dark,
    };

/// App [ThemeData] for one token scheme. Widgets are custom; Material
/// component themes stay at defaults.
ThemeData skyThemeData(SkyColors colors) {
  final base = colors.isDark ? ThemeData.dark() : ThemeData.light();
  return ThemeData(
    useMaterial3: true,
    brightness: colors.isDark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: colors.canvas,
    fontFamily: appFontFamily,
    extensions: <ThemeExtension<dynamic>>[colors],
    textTheme: base.textTheme.apply(
      fontFamily: appFontFamily,
      bodyColor: colors.ink,
      displayColor: colors.ink,
    ),
  );
}
