import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ChatContract;
import 'package:sky_flutter/features/settings/settings_screen.dart';
import 'package:sky_flutter/theme/app_theme.dart';
import 'package:sky_flutter/theme/theme_preference.dart';

import 'parity_support.dart';
import 'test_support.dart';

void main() {
  final viewports = readWebRects('settings');
  for (final entry in viewports.entries) {
    testWidgets('Settings landmarks within 1px of web at ${entry.key}', (
      tester,
    ) async {
      final size = viewportSize(entry.key);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        testApp(
          SettingsScreen(
            theme: ThemePreference.system,
            onThemeChange: (_) {},
            apiKey: '',
            onApiKeyChange: (_) {},
            defaultModel: ChatContract.current.defaultModel,
            defaultModelName: ChatContract.current.defaultModelName,
            onBack: () {},
          ),
          colors: SkyColors.light,
        ),
      );
      await tester.pumpAndSettle();

      final expected = entry.value;
      final failures = compareLandmarks(tester, expected);
      final passed = expected.length - failures.length;
      expect(
        passed / expected.length,
        greaterThanOrEqualTo(0.95),
        reason:
            'Settings ${entry.key}: $passed/${expected.length} landmarks within 1px\n'
            '${failures.join('\n')}',
      );
      // ignore: avoid_print
      print(
        'settings ${entry.key}: $passed/${expected.length} landmarks within 1px'
        '${failures.isEmpty ? '' : ' — misses: ${failures.join('; ')}'}',
      );
    });
  }
}
