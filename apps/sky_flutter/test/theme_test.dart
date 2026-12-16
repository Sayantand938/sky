import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_flutter/theme/app_theme.dart';
import 'package:sky_flutter/theme/breakpoints.dart';
import 'package:sky_flutter/theme/theme_preference.dart';

int _rgb(Color color) => color.toARGB32() & 0xFFFFFF;

String _cssBlock(String css, String pattern) {
  final match = RegExp(pattern, multiLine: true).firstMatch(css);
  if (match == null) fail('CSS block not found: $pattern');
  return match.group(1)!;
}

Map<String, Color> _parseColors(String block) {
  final result = <String, Color>{};
  final re = RegExp(r'--color-([a-z0-9-]+):\s*#([0-9a-fA-F]{6});');
  for (final match in re.allMatches(block)) {
    result[match.group(1)!] =
        Color(int.parse('FF${match.group(2)!}', radix: 16));
  }
  return result;
}

List<BoxShadow> _parseShadows(String value) {
  final layers = <BoxShadow>[];
  final layerRe = RegExp(
    r'(-?[\d.]+)(?:px)?\s+(-?[\d.]+)px\s+(-?[\d.]+)px(?:\s+(-?[\d.]+)px)?\s+rgba\(([\d.]+),\s*([\d.]+),\s*([\d.]+),\s*([\d.]+)\)',
  );
  for (final match in layerRe.allMatches(value)) {
    final spread = match.group(4);
    layers.add(
      BoxShadow(
        offset: Offset(
          double.parse(match.group(1)!),
          double.parse(match.group(2)!),
        ),
        blurRadius: double.parse(match.group(3)!),
        spreadRadius: spread == null ? 0 : double.parse(spread),
        color: Color.fromRGBO(
          int.parse(match.group(5)!),
          int.parse(match.group(6)!),
          int.parse(match.group(7)!),
          double.parse(match.group(8)!),
        ),
      ),
    );
  }
  return layers;
}

void main() {
  late String css;

  setUpAll(() {
    css = File('../sky_web/src/index.css').readAsStringSync();
  });

  test('web CSS has no breakpoint overrides; breakpoints match Tailwind', () {
    expect(css.contains('--breakpoint-'), isFalse);
    expect(Breakpoints.sm, 640);
    expect(Breakpoints.md, 768);
    expect(Breakpoints.lg, 1024);
    expect(Breakpoints.xl, 1280);
  });

  for (final entry in {
    'dark': SkyColors.dark,
    'light': SkyColors.light,
  }.entries) {
    test('${entry.key} color tokens match apps/sky_web/src/index.css', () {
      final block = entry.key == 'dark'
          ? _cssBlock(css, r'@theme\s*\{([\s\S]*?)\n\}')
          : _cssBlock(
              css,
              r":root\[data-theme='light'\]\s*\{([\s\S]*?)\n\}",
            );
      final web = _parseColors(block);
      expect(web, hasLength(15));
      final dart = entry.value;
      final mapping = <String, Color>{
        'canvas': dart.canvas,
        'surface': dart.surface,
        'surface-2': dart.surface2,
        'surface-3': dart.surface3,
        'ink': dart.ink,
        'muted': dart.muted,
        'primary': dart.primary,
        'on-primary': dart.onPrimary,
        'line': dart.line,
        'line-strong': dart.lineStrong,
        'danger': dart.danger,
        'ok': dart.ok,
        'canvas-glow': dart.canvasGlow,
        'primary-hover': dart.primaryHover,
        'surface-3-hover': dart.surface3Hover,
      };
      for (final token in mapping.entries) {
        expect(
          _rgb(web[token.key]!),
          _rgb(token.value),
          reason: '--color-${token.key}',
        );
      }
      expect(dart.isDark, entry.key == 'dark');
    });

    test('${entry.key} box shadows match apps/sky_web/src/index.css', () {
      final block = entry.key == 'dark'
          ? _cssBlock(css, r'@theme\s*\{([\s\S]*?)\n\}')
          : _cssBlock(
              css,
              r":root\[data-theme='light'\]\s*\{([\s\S]*?)\n\}",
            );
      final web = <String, List<BoxShadow>>{};
      final re = RegExp(r'--shadow-([a-z0-9-]+):\s*([^;]+);');
      for (final match in re.allMatches(block)) {
        web[match.group(1)!] = _parseShadows(match.group(2)!);
      }
      expect(web.keys.toSet(), {
        'elevation-1',
        'elevation-2',
        'elevation-3',
        'float',
        'composer-focus',
      });
      final dart = entry.value;
      final pairs = <String, List<BoxShadow>>{
        'elevation-1': dart.elevation1,
        'elevation-2': dart.elevation2,
        'elevation-3': dart.elevation3,
        'float': dart.floatShadow,
        'composer-focus': dart.composerFocus,
      };
      for (final pair in pairs.entries) {
        final expected = web[pair.key]!;
        final actual = pair.value;
        expect(actual, hasLength(expected.length), reason: pair.key);
        for (var i = 0; i < expected.length; i++) {
          expect(actual[i].offset, expected[i].offset, reason: '${pair.key}[$i]');
          expect(actual[i].blurRadius, expected[i].blurRadius,
              reason: '${pair.key}[$i]');
          expect(actual[i].spreadRadius, expected[i].spreadRadius,
              reason: '${pair.key}[$i]');
          expect(_rgb(actual[i].color), _rgb(expected[i].color),
              reason: '${pair.key}[$i]');
          expect(
            actual[i].color.a,
            closeTo(expected[i].color.a, 1 / 255),
            reason: '${pair.key}[$i] alpha',
          );
        }
      }
    });
  }

  test('theme data carries scheme, brightness and bundled font', () {
    for (final colors in [SkyColors.dark, SkyColors.light]) {
      final theme = skyThemeData(colors);
      expect(theme.brightness,
          colors.isDark ? Brightness.dark : Brightness.light);
      expect(theme.extension<SkyColors>(), same(colors));
      expect(theme.textTheme.bodyMedium?.fontFamily, 'JetBrainsMono');
      expect(theme.scaffoldBackgroundColor, colors.canvas);
    }
  });

  test('theme preference resolves light/dark/system like the web', () {
    expect(resolveSkyColors(ThemePreference.light, Brightness.dark),
        same(SkyColors.light));
    expect(resolveSkyColors(ThemePreference.dark, Brightness.light),
        same(SkyColors.dark));
    expect(resolveSkyColors(ThemePreference.system, Brightness.dark),
        same(SkyColors.dark));
    expect(resolveSkyColors(ThemePreference.system, Brightness.light),
        same(SkyColors.light));
    expect(ThemePreferenceX.fromStorage('light'), ThemePreference.light);
    expect(ThemePreferenceX.fromStorage('dark'), ThemePreference.dark);
    expect(ThemePreferenceX.fromStorage('system'), ThemePreference.system);
    expect(ThemePreferenceX.fromStorage('nope'), ThemePreference.system);
    expect(skyThemeMode(ThemePreference.system), ThemeMode.system);
    expect(skyThemeMode(ThemePreference.light), ThemeMode.light);
    expect(skyThemeMode(ThemePreference.dark), ThemeMode.dark);
  });

  test('theme tokens lerp between schemes', () {
    final mid = SkyColors.dark.lerp(SkyColors.light, 0.5);
    expect(mid.canvas, isNot(SkyColors.dark.canvas));
    expect(mid.canvas, isNot(SkyColors.light.canvas));
    expect(mid.elevation1, hasLength(2));
    expect(SkyColors.dark.copyWith(), same(SkyColors.dark));
  });
}
