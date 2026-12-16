import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_flutter/shared/ui/sky_brand_badge.dart';
import 'package:sky_flutter/shared/ui/sky_button.dart';
import 'package:sky_flutter/shared/ui/sky_card.dart';
import 'package:sky_flutter/shared/ui/sky_icon.dart';
import 'package:sky_flutter/shared/ui/sky_logo.dart';
import 'package:sky_flutter/shared/ui/sky_markdown.dart';
import 'package:sky_flutter/shared/ui/sky_material_surface.dart';
import 'package:sky_flutter/shared/ui/sky_text_field.dart';
import 'package:sky_flutter/shared/ui/lucide_icons.dart';
import 'package:sky_flutter/theme/app_theme.dart';

import 'test_support.dart';

const _captureKey = Key('capture');

Future<void> _pumpCapture(
  WidgetTester tester,
  Widget child, {
  required SkyColors colors,
  Size imageSize = const Size(360, 140),
}) async {
  tester.view.physicalSize = Size(
    imageSize.width + 80,
    imageSize.height + 80,
  );
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      Center(
        child: RepaintBoundary(
          key: _captureKey,
          child: SizedBox(
            width: imageSize.width,
            height: imageSize.height,
            child: ColoredBox(
              color: colors.canvas,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: child,
              ),
            ),
          ),
        ),
      ),
      colors: colors,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _expectGolden(WidgetTester tester, String path) =>
    expectLater(find.byKey(_captureKey), matchesGoldenFile(path));

const _themes = <String, SkyColors>{
  'dark': SkyColors.dark,
  'light': SkyColors.light,
};

void main() {
  for (final theme in _themes.entries) {
    final themeName = theme.key;
    final colors = theme.value;

    for (final variant in SkyButtonVariant.values) {
      for (final size in SkyButtonSize.values) {
        for (final shape in SkyButtonShape.values) {
          testWidgets(
              'golden SkyButton $themeName ${variant.name} ${size.name} ${shape.name}',
              (tester) async {
            final isIcon =
                size == SkyButtonSize.icon || size == SkyButtonSize.iconSm;
            await _pumpCapture(
              tester,
              Center(
                child: SkyButton(
                  variant: variant,
                  size: size,
                  shape: shape,
                  onPressed: () {},
                  label: isIcon ? null : (size == SkyButtonSize.md ? 'Save' : 'Retry'),
                  child: isIcon ? const SkyIcon('send', size: 16) : null,
                ),
              ),
              colors: colors,
              imageSize: const Size(220, 96),
            );
            await _expectGolden(
              tester,
              'goldens/button/${themeName}_${variant.name}_${size.name}_${shape.name}.png',
            );
          });
        }
      }
    }

    testWidgets('golden SkyLogo $themeName', (tester) async {
      await _pumpCapture(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 16),
            SkyLogo(size: 20),
            SizedBox(width: 16),
            SkyLogo(size: 32),
            SizedBox(width: 16),
            SkyLogo(size: 48),
          ],
        ),
        colors: colors,
        imageSize: const Size(260, 96),
      );
      await _expectGolden(tester, 'goldens/sky_logo_$themeName.png');
    });

    testWidgets('golden SkyBrandBadge $themeName', (tester) async {
      await _pumpCapture(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SkyBrandBadge(size: 36, logoSize: 20),
            SizedBox(width: 20),
            SkyBrandBadge(size: 56, logoSize: 32, elevation: 2),
          ],
        ),
        colors: colors,
        imageSize: const Size(220, 110),
      );
      await _expectGolden(tester, 'goldens/brand_badge_$themeName.png');
    });

    testWidgets('golden SkyCard $themeName', (tester) async {
      await _pumpCapture(
        tester,
        SizedBox(
          width: 340,
          child: SkyCard(
            child: Text(
              'Card content',
              style: TextStyle(color: colors.ink, fontSize: 14),
            ),
          ),
        ),
        colors: colors,
        imageSize: const Size(380, 130),
      );
      await _expectGolden(tester, 'goldens/card_$themeName.png');
    });

    testWidgets('golden SkyTextField $themeName', (tester) async {
      final states = <String, Widget>{
        'empty': const SkyTextField(hintText: 'Paste your OpenCode API key'),
        'filled': SkyTextField(
          controller: TextEditingController(text: 'sk-example-key'),
          hintText: 'Paste your OpenCode API key',
          trailing: const SkyIcon('eye', size: 16),
        ),
        'obscured': SkyTextField(
          controller: TextEditingController(text: 'sk-example-key'),
          hintText: 'Paste your OpenCode API key',
          obscureText: true,
          trailing: const SkyIcon('eye-off', size: 16),
        ),
      };
      for (final state in states.entries) {
        await _pumpCapture(
          tester,
          Center(
            child: SizedBox(width: 340, child: state.value),
          ),
          colors: colors,
          imageSize: const Size(380, 90),
        );
        await _expectGolden(
          tester,
          'goldens/text_field/${themeName}_${state.key}.png',
        );
      }

      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      await _pumpCapture(
        tester,
        Center(
          child: SizedBox(
            width: 340,
            child: SkyTextField(
              focusNode: focusNode,
              controller: TextEditingController(text: 'sk-focus'),
              hintText: 'Paste your OpenCode API key',
              trailing: const SkyIcon('eye', size: 16),
            ),
          ),
        ),
        colors: colors,
        imageSize: const Size(380, 90),
      );
      focusNode.requestFocus();
      await tester.pumpAndSettle();
      await _expectGolden(tester, 'goldens/text_field/${themeName}_focused.png');
    });

    testWidgets('golden SkyIcons $themeName', (tester) async {
      await _pumpCapture(
        tester,
        Wrap(
          spacing: 14,
          runSpacing: 10,
          children: [
            for (final name in lucideSvgs.keys)
              SizedBox(
                width: 60,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SkyIcon(name, size: 20, color: colors.ink),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.muted, fontSize: 8),
                    ),
                  ],
                ),
              ),
          ],
        ),
        colors: colors,
        imageSize: const Size(420, 240),
      );
      await _expectGolden(tester, 'goldens/icons_$themeName.png');
    });

    testWidgets('golden SkyMaterialSurface $themeName', (tester) async {
      await _pumpCapture(
        tester,
        SizedBox(
          width: 340,
          height: 140,
          child: SkyMaterialSurface(
            child: Center(
              child: Text(
                'Sky',
                style: TextStyle(
                  color: colors.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        colors: colors,
        imageSize: const Size(380, 180),
      );
      await _expectGolden(tester, 'goldens/material_surface_$themeName.png');
    });

    testWidgets('golden SkyMarkdown $themeName', (tester) async {
      await _pumpCapture(
        tester,
        SizedBox(
          width: 520,
          child: SkyMarkdown('''
# Heading one

Paragraph with a [link](https://example.com), **bold**, *italic* and `inline code`.

- bullet one
- bullet two
  - nested bullet

1. first
2. second

> Blockquote line

```dart
final answer = 42;
print(answer);
```

| Column | Value |
| --- | --- |
| Alpha | 100 |
| Beta | 200 |

- [x] done task
- [ ] open task

---
'''),
        ),
        colors: colors,
        imageSize: const Size(600, 760),
      );
      await _expectGolden(tester, 'goldens/markdown_$themeName.png');
    });
  }
}
