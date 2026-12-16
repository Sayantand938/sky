import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show ChatContract;
import 'package:sky_flutter/features/settings/settings_screen.dart';
import 'package:sky_flutter/theme/app_theme.dart';
import 'package:sky_flutter/theme/theme_preference.dart';

import 'test_support.dart';

/// Landmark rects measured from the frozen web oracle
/// (`apps/sky_web` at `portless`/static dist) at each viewport.
class _Landmark {
  const _Landmark(this.name, this.web, this.finder);
  final String name;
  final Rect web;
  final Finder finder;
}

Finder _key(String value) => find.byKey(ValueKey(value));

List<_Landmark> _landmarks(bool desktop) {
  final w = desktop ? 1280.0 : 390.0;
  final cardX = desktop ? 304.0 : 16.0;
  final cardW = desktop ? 672.0 : 348.0;
  final textX = desktop ? 325.0 : 33.0;
  final textW = desktop ? 630.0 : 314.0;
  final h2AppW = desktop ? 187.203 : 314.0;
  final h2ModelW = desktop ? 272.0 : 314.0;
  final descAppW = desktop ? 187.203 : 314.0;
  final descModelW = desktop ? 272.0 : 314.0;
  final descApiW = desktop ? 576.0 : 314.0;
  final headerY = 65.0;
  final cardYs = desktop
      ? [97.0, 205.0, 328.797, 512.594]
      : [89.0, 251.297, 427.094, 622.391];
  final cardHs = desktop
      ? [92.0, 107.797, 167.797, 251.297]
      : [146.297, 159.797, 179.297, 262.797];
  final h2Ys = desktop
      ? [119.844, 226.0, 349.797, 533.594]
      : [106.0, 268.297, 444.094, 639.391];
  final descYs = desktop
      ? [146.641, 252.797, 376.594, 560.391]
      : [132.797, 295.094, 470.891, 666.188];
  final descHs = desktop ? [19.5, 39.0, 39.0, 19.5] : [19.5, 39.0, 58.5, 39.0];
  final switcher = desktop
      ? const Rect.fromLTWH(643, 118, 312, 50)
      : const Rect.fromLTWH(33, 168.297, 314, 50);
  final optionY = desktop ? 123.0 : 173.297;
  final optionW = desktop ? 101.328 : 101.328;
  final optionXs = desktop
      ? [648.0, 748.656, 849.328]
      : [38.0, 139.328, 240.656];
  final pill = desktop
      ? const Rect.fromLTWH(643, 236.891, 312, 44)
      : const Rect.fromLTWH(33, 350.094, 314, 44);
  final apiInput = desktop
      ? const Rect.fromLTWH(325, 431.594, 550.531, 44)
      : const Rect.fromLTWH(33, 545.391, 234.531, 44);
  final eye = desktop
      ? const Rect.fromLTWH(835.531, 435.594, 36, 36)
      : const Rect.fromLTWH(227.531, 549.391, 36, 36);
  final save = desktop
      ? const Rect.fromLTWH(883.531, 431.594, 71.469, 44)
      : const Rect.fromLTWH(275.531, 545.391, 71.469, 44);
  final dl = desktop
      ? const Rect.fromLTWH(325, 595.891, 630, 147)
      : const Rect.fromLTWH(33, 721.188, 314, 147);
  final rowYs = desktop
      ? [596.891, 645.891, 694.891]
      : [722.188, 771.188, 820.188];
  final rowHs = [49.0, 49.0, 48.0];
  final dtYs = desktop
      ? [612.891, 661.891, 710.891]
      : [738.188, 787.188, 836.188];
  final kbdYs = desktop
      ? [608.891, 657.891, 706.891]
      : [734.188, 783.188, 832.188];
  final footer = desktop
      ? const Rect.fromLTWH(304, 779.891, 672, 23.5)
      : const Rect.fromLTWH(16, 901.188, 348, 23.5);

  return [
    _Landmark(
      'header',
      Rect.fromLTWH(0, 0, w, headerY),
      _key('settings-header'),
    ),
    _Landmark(
      'back',
      Rect.fromLTWH(desktop ? 304 : 16, 10, 44, 44),
      _key('settings-back'),
    ),
    _Landmark(
      'heading',
      Rect.fromLTWH(desktop ? 356 : 68, 24, 79.531, 16),
      _key('settings-heading-focus'),
    ),
    for (var i = 0; i < 4; i++)
      _Landmark(
        'card$i',
        Rect.fromLTWH(cardX, cardYs[i], cardW, cardHs[i]),
        _key(
          [
            'settings-appearance-card',
            'settings-model-card',
            'settings-api-card',
            'settings-shortcuts-card',
          ][i],
        ),
      ),
    _Landmark(
      'h2-appearance',
      Rect.fromLTWH(textX, h2Ys[0], h2AppW, 22.797),
      find.text('Appearance'),
    ),
    _Landmark(
      'h2-model',
      Rect.fromLTWH(textX, h2Ys[1], h2ModelW, 22.797),
      find.text('Model'),
    ),
    _Landmark(
      'h2-api',
      Rect.fromLTWH(textX, h2Ys[2], textW, 22.797),
      find.text('OpenCode Go API key'),
    ),
    _Landmark(
      'h2-shortcuts',
      Rect.fromLTWH(textX, h2Ys[3], textW, 22.797),
      find.text('Shortcuts'),
    ),
    _Landmark(
      'desc-appearance',
      Rect.fromLTWH(textX, descYs[0], descAppW, descHs[0]),
      find.text('Follows your device theme.'),
    ),
    _Landmark(
      'desc-model',
      Rect.fromLTWH(textX, descYs[1], descModelW, descHs[1]),
      find.text(
        'Sky uses the default DeepSeek model. Model switching is coming later.',
      ),
    ),
    _Landmark(
      'desc-api',
      Rect.fromLTWH(textX, descYs[2], descApiW, descHs[2]),
      find.text(
        'Stored only in this browser and sent to your local backend. '
        'Leave it empty to use the OpenCode login on this machine.',
      ),
    ),
    _Landmark(
      'desc-shortcuts',
      Rect.fromLTWH(textX, descYs[3], textW, descHs[3]),
      find.text('Keyboard controls and commands for the conversation.'),
    ),
    _Landmark('switcher', switcher, _key('settings-theme-switcher')),
    for (var i = 0; i < 3; i++)
      _Landmark(
        'option$i',
        Rect.fromLTWH(optionXs[i], optionY, optionW, 40),
        _key('theme-option-${['system', 'light', 'dark'][i]}'),
      ),
    _Landmark('model-pill', pill, _key('settings-model-pill')),
    _Landmark('api-input', apiInput, _key('settings-api-key-field')),
    _Landmark('eye', eye, _key('settings-toggle-key')),
    _Landmark('save', save, _key('settings-save-key')),
    _Landmark('shortcuts-list', dl, _key('settings-shortcuts-list')),
    for (var i = 0; i < 3; i++)
      _Landmark(
        'shortcut-row$i',
        Rect.fromLTWH(textX, rowYs[i], textW, rowHs[i]),
        _key('settings-shortcut-row-$i'),
      ),
    _Landmark(
      'dt0',
      Rect.fromLTWH(textX, dtYs[0], 86.406, 16),
      find.text('Send message'),
    ),
    _Landmark(
      'dt1',
      Rect.fromLTWH(textX, dtYs[1], 72.016, 16),
      find.text('Add a line'),
    ),
    _Landmark(
      'dt2',
      Rect.fromLTWH(textX, dtYs[2], 115.203, 16),
      find.text('Start a new chat'),
    ),
    _Landmark(
      'kbd0',
      Rect.fromLTWH(desktop ? 900.984 : 292.984, kbdYs[0], 54.016, 26),
      _key('settings-shortcut-kbd-0'),
    ),
    _Landmark(
      'kbd1',
      Rect.fromLTWH(desktop ? 843.391 : 235.391, kbdYs[1], 111.609, 26),
      _key('settings-shortcut-kbd-1'),
    ),
    _Landmark(
      'kbd2',
      Rect.fromLTWH(desktop ? 908.188 : 300.188, kbdYs[2], 46.813, 26),
      _key('settings-shortcut-kbd-2'),
    ),
    _Landmark('footer', footer, _key('settings-footer')),
  ];
}

void main() {
  for (final desktop in [true, false]) {
    testWidgets(
      'Settings landmarks within 1px of web at ${desktop ? '1280x1400' : '390x844'}',
      (tester) async {
        tester.view.physicalSize = desktop
            ? const Size(1280, 1400)
            : const Size(390, 844);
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

        final landmarks = _landmarks(desktop);
        final failures = <String>[];
        for (final landmark in landmarks) {
          final actual = tester.getRect(landmark.finder);
          final web = landmark.web;
          final deltas = [
            (actual.left - web.left).abs(),
            (actual.top - web.top).abs(),
            (actual.width - web.width).abs(),
            (actual.height - web.height).abs(),
          ];
          if (deltas.any((delta) => delta > 1.0)) {
            failures.add(
              '${landmark.name}: actual $actual vs web $web '
              '(deltas ${deltas.map((d) => d.toStringAsFixed(3)).join(', ')})',
            );
          }
        }
        expect(
          failures,
          isEmpty,
          reason:
              '${landmarks.length - failures.length}/${landmarks.length} landmarks within 1px',
        );
        // ignore: avoid_print
        print(
          '${desktop ? 'desktop' : 'mobile'}: ${landmarks.length}/${landmarks.length} landmarks within 1px',
        );
      },
    );
  }
}
