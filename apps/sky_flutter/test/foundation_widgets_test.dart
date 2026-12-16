import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_flutter/shared/ui/sky_brand_badge.dart';
import 'package:sky_flutter/shared/ui/sky_button.dart';
import 'package:sky_flutter/shared/ui/sky_card.dart';
import 'package:sky_flutter/shared/ui/sky_icon.dart';
import 'package:sky_flutter/shared/ui/sky_logo.dart';
import 'package:sky_flutter/shared/ui/sky_markdown.dart';
import 'package:sky_flutter/shared/ui/sky_material_surface.dart';
import 'package:sky_flutter/shared/ui/sky_text_field.dart';
import 'package:sky_flutter/theme/app_theme.dart';

import 'test_support.dart';

void main() {
  testWidgets('SkyButton variants, sizes and shapes render and respond', (
    tester,
  ) async {
    var taps = 0;
    for (final variant in SkyButtonVariant.values) {
      for (final size in SkyButtonSize.values) {
        for (final shape in SkyButtonShape.values) {
          final isIcon =
              size == SkyButtonSize.icon || size == SkyButtonSize.iconSm;
          await tester.pumpWidget(
            testApp(
              Center(
                child: SkyButton(
                  key: ValueKey('${variant.name}-${size.name}-${shape.name}'),
                  variant: variant,
                  size: size,
                  shape: shape,
                  onPressed: () => taps++,
                  label: isIcon ? null : 'Button',
                  child: isIcon ? const SkyIcon('send', size: 16) : null,
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(SkyButton));
          await tester.pump();
          expect(taps, greaterThan(0));
        }
      }
    }
  });

  testWidgets('SkyButton disabled does not call onPressed and shows 40%', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      testApp(
        Center(
          child: SkyButton(
            onPressed: null,
            label: 'Disabled',
            semanticLabel: 'Disabled action',
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SkyButton));
    await tester.pump();
    expect(taps, 0);
    final opacity = tester.widget<AnimatedOpacity>(
      find.descendant(
        of: find.byType(SkyButton),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacity.opacity, 0.4);
  });

  testWidgets('SkyButton activates from keyboard', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      testApp(
        Center(
          child: SkyButton(
            autofocus: true,
            onPressed: () => taps++,
            label: 'Go',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('SkyLogo and SkyIcon draw bundled SVGs', (tester) async {
    await tester.pumpWidget(
      testApp(
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SkyLogo(size: 20),
              SkyBrandBadge(),
              SkyIcon('settings', size: 18),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SkyBrandBadge uses light border/different background', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(const Center(child: SkyBrandBadge(size: 36)), colors: SkyColors.light),
    );
    await tester.pumpAndSettle();
    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(SkyBrandBadge),
        matching: find.byType(Container),
      ).first,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, SkyColors.light.surface3);
    expect((decoration.border! as Border).top.color, SkyColors.light.lineStrong);

    await tester.pumpWidget(
      testApp(const Center(child: SkyBrandBadge(size: 36))),
    );
    await tester.pumpAndSettle();
    final darkContainer = tester.widget<Container>(
      find.descendant(
        of: find.byType(SkyBrandBadge),
        matching: find.byType(Container),
      ).first,
    );
    final darkDecoration = darkContainer.decoration! as BoxDecoration;
    expect(darkDecoration.color, SkyColors.dark.primary);
    expect(darkDecoration.border, isNull);
  });

  testWidgets('SkyCard switches padding at the sm breakpoint', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      testApp(const SizedBox(width: 400, child: SkyCard(child: SizedBox(height: 10)))),
    );
    Container container() => tester.widget<Container>(
          find.descendant(
            of: find.byType(SkyCard),
            matching: find.byType(Container),
          ).first,
        );
    expect(container().padding, const EdgeInsets.all(20));
    expect((container().decoration! as BoxDecoration).borderRadius,
        BorderRadius.circular(16));

    tester.view.physicalSize = const Size(390, 600);
    await tester.pumpWidget(
      testApp(const SizedBox(width: 400, child: SkyCard(child: SizedBox(height: 10)))),
    );
    expect(container().padding, const EdgeInsets.all(16));
  });

  testWidgets('SkyTextField edits text and exposes trailing widget', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? submitted;
    await tester.pumpWidget(
      testApp(
        Center(
          child: SizedBox(
            width: 360,
            child: SkyTextField(
              controller: controller,
              hintText: 'Paste your key',
              trailing: const SkyIcon('eye', size: 16),
              onSubmitted: (value) => submitted = value,
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();
    expect(controller.text, 'abc');
    expect(find.byType(SkyIcon), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(submitted, 'abc');
  });

  testWidgets('SkyMarkdown renders GFM tables, code and task lists', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: SkyMarkdown('''
# Heading

| Name | Value |
| --- | --- |
| Alpha | 1 |

```dart
final x = 1;
```

- [x] done task

> quoted text

Inline `code` and **bold**.
'''),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(MarkdownBody), findsOneWidget);
    expect(find.textContaining('Alpha'), findsWidgets);
    expect(find.textContaining('final x = 1;'), findsWidgets);
    expect(find.textContaining('quoted text'), findsWidgets);
  });

  testWidgets('SkyMaterialSurface paints its child over the gradient', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const SizedBox(
          width: 300,
          height: 120,
          child: SkyMaterialSurface(child: Center(child: Text('Surface'))),
        ),
      ),
    );
    expect(find.text('Surface'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
