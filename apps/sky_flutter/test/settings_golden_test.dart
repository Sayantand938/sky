import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show ChatContract;
import 'package:sky_flutter/features/settings/settings_screen.dart';
import 'package:sky_flutter/theme/app_theme.dart';
import 'package:sky_flutter/theme/theme_preference.dart';

import 'test_support.dart';

const _captureKey = Key('settings-capture');

Future<void> _pumpSettings(
  WidgetTester tester, {
  required Size size,
  required SkyColors colors,
  required ThemePreference theme,
  String apiKey = '',
  bool themeLoading = false,
  String? themeError,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      RepaintBoundary(
        key: _captureKey,
        child: SizedBox.expand(
          child: SettingsScreen(
            theme: theme,
            onThemeChange: (_) {},
            themeLoading: themeLoading,
            themeError: themeError,
            onRetryTheme: () {},
            apiKey: apiKey,
            onApiKeyChange: (_) {},
            defaultModel: ChatContract.current.defaultModel,
            defaultModelName: ChatContract.current.defaultModelName,
            onBack: () {},
          ),
        ),
      ),
      colors: colors,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _expectGolden(WidgetTester tester, String name) => expectLater(
  find.byKey(_captureKey),
  matchesGoldenFile('goldens/settings/$name.png'),
);

void main() {
  testWidgets('golden Settings dark system empty', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.dark,
      theme: ThemePreference.system,
    );
    await _expectGolden(tester, 'dark_system_empty');
  });

  testWidgets('golden Settings light system empty', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.light,
      theme: ThemePreference.system,
    );
    await _expectGolden(tester, 'light_system_empty');
  });

  testWidgets('golden Settings light light selected API key saved', (
    tester,
  ) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.light,
      theme: ThemePreference.light,
      apiKey: 'sk-saved-example',
    );
    await _expectGolden(tester, 'light_light_saved');
  });

  testWidgets('golden Settings dark dark selected focused dirty key', (
    tester,
  ) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.dark,
      theme: ThemePreference.dark,
    );
    await tester.tap(find.byKey(const ValueKey('settings-toggle-key')));
    await tester.pump();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'sk-draft-key');
    await tester.pumpAndSettle();
    await _expectGolden(tester, 'dark_dark_key_focused_dirty');
  });

  testWidgets('golden Settings light mobile system empty', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(390, 844),
      colors: SkyColors.light,
      theme: ThemePreference.system,
    );
    await _expectGolden(tester, 'light_mobile_system_empty');
  });

  testWidgets('golden Settings light keyboard focused theme option', (
    tester,
  ) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.light,
      theme: ThemePreference.system,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await _expectGolden(tester, 'light_focus_theme_option');
  });

  testWidgets('golden Settings light theme loading', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.light,
      theme: ThemePreference.system,
      themeLoading: true,
    );
    await _expectGolden(tester, 'light_theme_loading');
  });

  testWidgets('golden Settings dark theme loading', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.dark,
      theme: ThemePreference.system,
      themeLoading: true,
    );
    await _expectGolden(tester, 'dark_theme_loading');
  });

  testWidgets('golden Settings light theme error retry', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.light,
      theme: ThemePreference.system,
      themeError: 'Could not load settings.',
    );
    await _expectGolden(tester, 'light_theme_error');
  });

  testWidgets('golden Settings dark theme error retry', (tester) async {
    await _pumpSettings(
      tester,
      size: const Size(1280, 900),
      colors: SkyColors.dark,
      theme: ThemePreference.system,
      themeError: 'Could not load settings.',
    );
    await _expectGolden(tester, 'dark_theme_error');
  });
}
