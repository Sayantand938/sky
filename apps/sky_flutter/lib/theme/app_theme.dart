import 'package:material_ui/material_ui.dart';

import 'theme_preference.dart';

/// Theme tokens copied from `apps/sky_web/src/index.css` (both schemes).
///
/// Every color and shadow in the web stylesheet has a field here; widgets read
/// tokens through `context.sky` instead of literals.
class SkyColors extends ThemeExtension<SkyColors> {
  const SkyColors({
    required this.isDark,
    required this.canvas,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.ink,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.line,
    required this.lineStrong,
    required this.danger,
    required this.ok,
    required this.canvasGlow,
    required this.primaryHover,
    required this.surface3Hover,
    required this.elevation1,
    required this.elevation2,
    required this.elevation3,
    required this.floatShadow,
    required this.composerFocus,
  });

  final bool isDark;
  final Color canvas;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color ink;
  final Color muted;
  final Color primary;
  final Color onPrimary;
  final Color line;
  final Color lineStrong;
  final Color danger;
  final Color ok;
  final Color canvasGlow;
  final Color primaryHover;
  final Color surface3Hover;
  final List<BoxShadow> elevation1;
  final List<BoxShadow> elevation2;
  final List<BoxShadow> elevation3;
  final List<BoxShadow> floatShadow;
  final List<BoxShadow> composerFocus;

  /// Cool graphite dark scheme (CSS defaults).
  static const SkyColors dark = SkyColors(
    isDark: true,
    canvas: Color(0xFF0B0C0E),
    surface: Color(0xFF111316),
    surface2: Color(0xFF181B1F),
    surface3: Color(0xFF23272D),
    ink: Color(0xFFF1F3F5),
    muted: Color(0xFFA4ACB7),
    primary: Color(0xFFF1F3F5),
    onPrimary: Color(0xFF0B0C0E),
    line: Color(0xFF2B3037),
    lineStrong: Color(0xFF404852),
    danger: Color(0xFFF1F3F5),
    ok: Color(0xFFF1F3F5),
    canvasGlow: Color(0xFF13161A),
    primaryHover: Color(0xFFFFFFFF),
    surface3Hover: Color(0xFF2D3239),
    elevation1: [
      BoxShadow(color: Color(0x66000000), offset: Offset(0, 1), blurRadius: 2),
      BoxShadow(color: Color(0x38000000), offset: Offset(0, 1), blurRadius: 3),
    ],
    elevation2: [
      BoxShadow(color: Color(0x6B000000), offset: Offset(0, 2), blurRadius: 6),
      BoxShadow(color: Color(0x4D000000), offset: Offset(0, 1), blurRadius: 2),
    ],
    elevation3: [
      BoxShadow(color: Color(0x73000000), offset: Offset(0, 10), blurRadius: 24),
      BoxShadow(color: Color(0x52000000), offset: Offset(0, 3), blurRadius: 8),
    ],
    floatShadow: [
      BoxShadow(color: Color(0x80000000), offset: Offset(0, 14), blurRadius: 32),
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 4), blurRadius: 10),
    ],
    composerFocus: [
      BoxShadow(color: Color(0x8C000000), offset: Offset(0, 18), blurRadius: 40),
      BoxShadow(color: Color(0x59000000), offset: Offset(0, 6), blurRadius: 14),
    ],
  );

  /// Light scheme from `:root[data-theme='light']`.
  static const SkyColors light = SkyColors(
    isDark: false,
    canvas: Color(0xFFF2F4F6),
    surface: Color(0xFFF8F9FB),
    surface2: Color(0xFFFFFFFF),
    surface3: Color(0xFFE6E9ED),
    ink: Color(0xFF101317),
    muted: Color(0xFF58616D),
    primary: Color(0xFF101317),
    onPrimary: Color(0xFFFBFCFD),
    line: Color(0xFFDCE0E6),
    lineStrong: Color(0xFFB7BEC8),
    danger: Color(0xFF101317),
    ok: Color(0xFF101317),
    canvasGlow: Color(0xFFFFFFFF),
    primaryHover: Color(0xFF000000),
    surface3Hover: Color(0xFFDADEE4),
    elevation1: [
      BoxShadow(color: Color(0x12101317), offset: Offset(0, 1), blurRadius: 2),
      BoxShadow(color: Color(0x0D101317), offset: Offset(0, 1), blurRadius: 3),
    ],
    elevation2: [
      BoxShadow(color: Color(0x14101317), offset: Offset(0, 2), blurRadius: 6),
      BoxShadow(color: Color(0x0D101317), offset: Offset(0, 1), blurRadius: 2),
    ],
    elevation3: [
      BoxShadow(color: Color(0x14101317), offset: Offset(0, 10), blurRadius: 24),
      BoxShadow(color: Color(0x0D101317), offset: Offset(0, 3), blurRadius: 8),
    ],
    floatShadow: [
      BoxShadow(color: Color(0x1C101317), offset: Offset(0, 16), blurRadius: 36),
      BoxShadow(color: Color(0x0F101317), offset: Offset(0, 4), blurRadius: 10),
    ],
    composerFocus: [
      BoxShadow(color: Color(0x24101317), offset: Offset(0, 18), blurRadius: 40),
      BoxShadow(color: Color(0x14101317), offset: Offset(0, 6), blurRadius: 14),
    ],
  );

  /// Keyed by the resolved scheme id (`data-theme`).
  static const Map<String, SkyColors> schemes = <String, SkyColors>{
    'dark': dark,
    'light': light,
  };

  @override
  SkyColors copyWith() => this;

  @override
  SkyColors lerp(SkyColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    List<BoxShadow> mixShadows(List<BoxShadow> a, List<BoxShadow> b) {
      if (a.length != b.length) return t < 0.5 ? a : b;
      return [
        for (var i = 0; i < a.length; i++)
          BoxShadow(
            color: mix(a[i].color, b[i].color),
            offset: Offset.lerp(a[i].offset, b[i].offset, t)!,
            blurRadius: a[i].blurRadius +
                (b[i].blurRadius - a[i].blurRadius) * t,
            spreadRadius: a[i].spreadRadius +
                (b[i].spreadRadius - a[i].spreadRadius) * t,
          ),
      ];
    }

    return SkyColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      surface2: mix(surface2, other.surface2),
      surface3: mix(surface3, other.surface3),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      line: mix(line, other.line),
      lineStrong: mix(lineStrong, other.lineStrong),
      danger: mix(danger, other.danger),
      ok: mix(ok, other.ok),
      canvasGlow: mix(canvasGlow, other.canvasGlow),
      primaryHover: mix(primaryHover, other.primaryHover),
      surface3Hover: mix(surface3Hover, other.surface3Hover),
      elevation1: mixShadows(elevation1, other.elevation1),
      elevation2: mixShadows(elevation2, other.elevation2),
      elevation3: mixShadows(elevation3, other.elevation3),
      floatShadow: mixShadows(floatShadow, other.floatShadow),
      composerFocus: mixShadows(composerFocus, other.composerFocus),
    );
  }
}

extension SkyThemeContext on BuildContext {
  /// The active [SkyColors] token set.
  SkyColors get sky => Theme.of(this).extension<SkyColors>()!;
}

/// Resolves the web `system/light/dark` preference + platform brightness.
SkyColors resolveSkyColors(
  ThemePreference preference,
  Brightness platformBrightness,
) =>
    switch (preference) {
      ThemePreference.light => SkyColors.light,
      ThemePreference.dark => SkyColors.dark,
      ThemePreference.system => platformBrightness == Brightness.light
          ? SkyColors.light
          : SkyColors.dark,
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
    fontFamily: 'JetBrainsMono',
    extensions: <ThemeExtension<dynamic>>[colors],
    textTheme: base.textTheme.apply(
      fontFamily: 'JetBrainsMono',
      bodyColor: colors.ink,
      displayColor: colors.ink,
    ),
  );
}
