import 'dart:async';

import 'dart:ui' show CheckedState;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show ChatModel;
import 'package:sky_flutter/features/settings/settings_controller.dart';
import 'package:sky_flutter/features/settings/settings_screen.dart';
import 'package:sky_flutter/shared/ui/sky_button.dart';
import 'package:sky_flutter/shared/ui/sky_icon.dart';
import 'package:sky_flutter/theme/app_theme.dart';
import 'package:sky_flutter/theme/theme_preference.dart';

import 'test_support.dart';

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

class _Harness extends StatefulWidget {
  const _Harness({super.key, this.initialApiKey = ''});

  final String initialApiKey;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  ThemePreference theme = ThemePreference.system;
  late String apiKey;
  int backCount = 0;
  final List<ThemePreference> themeChanges = [];
  final List<String> apiKeyChanges = [];
  ChatModel model = ChatModel.deepseekFlash;
  final List<ChatModel> modelChanges = [];

  @override
  void initState() {
    super.initState();
    apiKey = widget.initialApiKey;
  }

  @override
  Widget build(BuildContext context) {
    return SettingsScreen(
      theme: theme,
      onThemeChange: (value) {
        themeChanges.add(value);
        setState(() => theme = value);
      },
      apiKey: apiKey,
      onApiKeyChange: (value) {
        apiKeyChanges.add(value);
        setState(() => apiKey = value);
      },
      model: model,
      onModelChange: (value) {
        modelChanges.add(value);
        setState(() => model = value);
      },
      onBack: () {
        backCount++;
      },
    );
  }
}

class _FocusRestoreHarness extends StatefulWidget {
  const _FocusRestoreHarness({super.key, required this.onEscapeBack});

  final VoidCallback onEscapeBack;

  @override
  State<_FocusRestoreHarness> createState() => _FocusRestoreHarnessState();
}

class _FocusRestoreHarnessState extends State<_FocusRestoreHarness> {
  bool showSettings = false;
  final FocusNode previousFocus = FocusNode(debugLabel: 'previous');

  void open() => setState(() => showSettings = true);

  @override
  void dispose() {
    previousFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          child: TextButton(
            focusNode: previousFocus,
            onPressed: () {},
            child: const Text('Previous'),
          ),
        ),
        if (showSettings)
          Positioned.fill(
            child: SettingsScreen(
              theme: ThemePreference.system,
              onThemeChange: (_) {},
              apiKey: '',
              onApiKeyChange: (_) {},
              model: ChatModel.deepseekFlash,
              onModelChange: (_) {},
              onBack: () {
                widget.onEscapeBack();
                setState(() => showSettings = false);
              },
            ),
          ),
      ],
    );
  }
}

class _ControllerHost extends StatefulWidget {
  const _ControllerHost({required this.controller});

  final SettingsController controller;

  @override
  State<_ControllerHost> createState() => _ControllerHostState();
}

class _ControllerHostState extends State<_ControllerHost> {
  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void didUpdateWidget(_ControllerHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: skyThemeData(SkyColors.light),
      darkTheme: skyThemeData(SkyColors.dark),
      themeMode: skyThemeMode(controller.themePreference),
      builder: (context, child) {
        final colors = context.sky;
        return DefaultTextStyle(
          style: TextStyle(
            fontFamily: 'JetBrainsMono',
            fontSize: 16,
            color: colors.ink,
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: SettingsScreen(
        theme: controller.themePreference,
        onThemeChange: (value) {
          unawaited(controller.setThemePreference(value));
        },
        apiKey: controller.apiKey,
        onApiKeyChange: (value) {
          unawaited(controller.setApiKey(value));
        },
        model: controller.modelPreference,
        onModelChange: (value) {
          unawaited(controller.setModelPreference(value));
        },
        modelError: controller.modelError,
        onBack: () {},
      ),
    );
  }
}

void main() {
  testWidgets('Settings renders exact sections and copy', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    await tester.pumpWidget(testApp(_Harness(), colors: SkyColors.light));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    final back = tester.widget<SkyButton>(
      find.byKey(const ValueKey('settings-back')),
    );
    expect(back.semanticLabel, 'Back to chat');
    expect(back.variant, SkyButtonVariant.ghost);
    expect(back.size, SkyButtonSize.iconSm);

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Follows your device theme.'), findsOneWidget);
    for (final label in ['System', 'Light', 'Dark']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Model'), findsOneWidget);
    expect(
      find.text(
        'Sky uses DeepSeek or Muse Ember for replies. Switch freely here.',
      ),
      findsOneWidget,
    );
    expect(find.text('DeepSeek \u00b7 High'), findsOneWidget);
    expect(find.text('Muse Ember \u00b7 XHigh'), findsNothing);
    expect(
      find.bySemanticsLabel('Model: DeepSeek V4.1 Flash 1214, high reasoning'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((w) => w is SkyIcon && w.name == 'lock'),
      findsNothing,
    );

    expect(find.text('OpenCode Go API key'), findsOneWidget);
    expect(
      find.text(
        'Kept in secure storage on this device and sent to OpenCode Go with '
        'each message. Required to chat.',
      ),
      findsOneWidget,
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration?.hintText, 'Paste your OpenCode API key');
    expect(field.obscureText, isTrue);

    expect(find.text('Shortcuts'), findsOneWidget);
    expect(
      find.text('Keyboard controls and commands for the conversation.'),
      findsOneWidget,
    );
    for (final pair in [
      ('Send message', 'Enter'),
      ('Add a line', 'Shift + Enter'),
      ('Start a new chat', '/new'),
    ]) {
      expect(find.text(pair.$1), findsOneWidget);
      expect(find.text(pair.$2), findsOneWidget);
    }
    expect(find.text('Chats are stored on this device.'), findsOneWidget);
  });

  testWidgets('model dropdown selects model and reports change', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(testApp(_Harness(key: key)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-model-dropdown')),
      findsOneWidget,
    );
    expect(find.text('DeepSeek \u00b7 High'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Model: DeepSeek V4.1 Flash 1214, high reasoning'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-model-museEmber')),
      findsNothing,
    );
    final state = key.currentState!;
    expect(state.model, ChatModel.deepseekFlash);

    await tester.tap(find.byKey(const ValueKey('settings-model-dropdown')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-model-deepseekFlash')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('settings-model-museEmber')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Muse Ember 1.1, xhigh reasoning'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('settings-model-museEmber')));
    await tester.pumpAndSettle();
    expect(state.model, ChatModel.museEmber);
    expect(state.modelChanges, [ChatModel.museEmber]);
    expect(find.text('Muse Ember \u00b7 XHigh'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-model-museEmber')),
      findsNothing,
    );
  });
  testWidgets('Theme pill switches copy, callback and sliding thumb', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(testApp(_Harness(key: key)));
    await tester.pumpAndSettle();

    final switcher = find.byKey(const ValueKey('settings-theme-switcher'));
    AnimatedPositioned thumb() => tester.widget<AnimatedPositioned>(
      find.descendant(of: switcher, matching: find.byType(AnimatedPositioned)),
    );
    final initialLeft = thumb().left!;
    expect(initialLeft, closeTo(0, 0.01));
    expect(thumb().duration, const Duration(milliseconds: 200));

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(key.currentState!.themeChanges, [ThemePreference.light]);
    expect(key.currentState!.theme, ThemePreference.light);
    expect(find.text('Always uses the light theme.'), findsOneWidget);
    expect(thumb().left, greaterThan(initialLeft));

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(key.currentState!.theme, ThemePreference.dark);
    expect(find.text('Always uses the dark theme.'), findsOneWidget);

    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(key.currentState!.theme, ThemePreference.system);
    expect(find.text('Follows your device theme.'), findsOneWidget);
  });

  testWidgets('Reduced motion disables theme pill transitions', (tester) async {
    _setViewport(tester, const Size(1280, 900));
    await tester.pumpWidget(
      testApp(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: _Harness(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final positioned = tester.widget<AnimatedPositioned>(
      find.descendant(
        of: find.byKey(const ValueKey('settings-theme-switcher')),
        matching: find.byType(AnimatedPositioned),
      ),
    );
    expect(positioned.duration, Duration.zero);

    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(find.text('Always uses the dark theme.'), findsOneWidget);
  });

  testWidgets('Theme options expose radio semantics and keyboard arrows', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    final semantics = tester.ensureSemantics();
    final key = GlobalKey<_HarnessState>();
    await tester.pumpWidget(testApp(_Harness(key: key)));
    await tester.pumpAndSettle();

    final headingFocus = tester.widget<Focus>(
      find.byKey(const ValueKey('settings-heading-focus')),
    );
    expect(headingFocus.focusNode!.hasFocus, isTrue);

    final systemSemantics = tester.getSemantics(
      find.bySemanticsLabel(RegExp('System')),
    );
    expect(systemSemantics.label, contains('System'));
    expect(systemSemantics.flagsCollection.isChecked, CheckedState.isTrue);
    expect(systemSemantics.flagsCollection.isInMutuallyExclusiveGroup, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(key.currentState!.theme, ThemePreference.light);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(key.currentState!.theme, ThemePreference.dark);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(key.currentState!.theme, ThemePreference.light);
    semantics.dispose();
  });

  testWidgets('Back button and Escape return to chat and restore focus', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    var backCount = 0;
    final harnessKey = GlobalKey<_FocusRestoreHarnessState>();
    await tester.pumpWidget(
      testApp(
        _FocusRestoreHarness(key: harnessKey, onEscapeBack: () => backCount++),
      ),
    );
    await tester.pumpAndSettle();
    harnessKey.currentState!.previousFocus.requestFocus();
    await tester.pump();
    expect(harnessKey.currentState!.previousFocus.hasFocus, isTrue);

    harnessKey.currentState!.open();
    await tester.pumpAndSettle();
    final headingFocus = tester.widget<Focus>(
      find.byKey(const ValueKey('settings-heading-focus')),
    );
    expect(headingFocus.focusNode!.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey('settings-back')));
    await tester.pumpAndSettle();
    expect(backCount, 1);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(harnessKey.currentState!.previousFocus.hasFocus, isTrue);

    harnessKey.currentState!.open();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(backCount, 2);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(harnessKey.currentState!.previousFocus.hasFocus, isTrue);
  });

  testWidgets(
    'API key save trims, persists, shows saved note, toggles visibility',
    (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final key = GlobalKey<_HarnessState>();
      await tester.pumpWidget(testApp(_Harness(key: key)));
      await tester.pumpAndSettle();

      SkyButton saveButton() => tester.widget<SkyButton>(
        find.byKey(const ValueKey('settings-save-key')),
      );
      expect(saveButton().onPressed, isNull);
      expect(find.text('API key saved on this device.'), findsNothing);

      await tester.enterText(find.byType(TextField), '  sk-test-123  ');
      await tester.pump();
      expect(saveButton().onPressed, isNotNull);
      expect(find.text('API key saved on this device.'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('settings-save-key')));
      await tester.pumpAndSettle();
      expect(key.currentState!.apiKeyChanges, ['sk-test-123']);
      expect(key.currentState!.apiKey, 'sk-test-123');
      expect(find.text('API key saved on this device.'), findsOneWidget);
      expect(saveButton().onPressed, isNull);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'sk-test-123');
      expect(field.obscureText, isTrue);

      await tester.tap(find.byKey(const ValueKey('settings-toggle-key')));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText,
        isFalse,
      );
      final hideButton = tester.widget<SkyButton>(
        find.byKey(const ValueKey('settings-toggle-key')),
      );
      expect(hideButton.semanticLabel, 'Hide API key');
      expect(
        find.byWidgetPredicate((w) => w is SkyIcon && w.name == 'eye-off'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(saveButton().onPressed, isNotNull);
      await tester.tap(find.byKey(const ValueKey('settings-save-key')));
      await tester.pumpAndSettle();
      expect(key.currentState!.apiKeyChanges.last, '');
      expect(key.currentState!.apiKey, '');
      expect(find.text('API key saved on this device.'), findsNothing);
      expect(saveButton().onPressed, isNull);
    },
  );

  testWidgets(
    'API key shows saved note for initial stored key and Enter saves',
    (tester) async {
      _setViewport(tester, const Size(1280, 900));
      final key = GlobalKey<_HarnessState>();
      await tester.pumpWidget(
        testApp(_Harness(key: key, initialApiKey: 'sk-stored')),
      );
      await tester.pumpAndSettle();
      expect(find.text('API key saved on this device.'), findsOneWidget);
      expect(
        tester
            .widget<SkyButton>(find.byKey(const ValueKey('settings-save-key')))
            .onPressed,
        isNull,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'sk-stored',
      );

      await tester.enterText(find.byType(TextField), ' sk-new ');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(key.currentState!.apiKey, 'sk-new');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'sk-new',
      );
      expect(find.text('API key saved on this device.'), findsOneWidget);
    },
  );

  testWidgets('Responsive layout matches sm breakpoint and mobile gutter', (
    tester,
  ) async {
    Future<void> pumpAt(Size size, SkyColors colors) async {
      _setViewport(tester, size);
      await tester.pumpWidget(testApp(const _Harness(), colors: colors));
      await tester.pumpAndSettle();
    }

    await pumpAt(const Size(1280, 900), SkyColors.light);
    final card = find.byKey(const ValueKey('settings-appearance-card'));
    final switcher = find.byKey(const ValueKey('settings-theme-switcher'));
    expect(tester.getRect(card), const Rect.fromLTWH(304, 97, 672, 92));
    expect(tester.getRect(switcher), const Rect.fromLTWH(643, 118, 312, 50));
    final systemOption = tester.getRect(
      find.byKey(const ValueKey('theme-option-system')),
    );
    expect(systemOption.left, 648);
    expect(systemOption.top, 123);
    expect(systemOption.width, closeTo(100.66, 0.05));
    expect(systemOption.height, 40);

    await pumpAt(const Size(639, 1000), SkyColors.light);
    final smallCard = tester.getRect(card);
    final smallSwitcher = tester.getRect(switcher);
    expect(smallCard.left, 16);
    expect(smallCard.width, 607);
    expect(smallSwitcher.left, 33);
    expect(smallSwitcher.width, 573);
    expect(
      smallSwitcher.top,
      greaterThan(tester.getRect(find.text('Appearance')).bottom),
    );

    await pumpAt(const Size(640, 1000), SkyColors.light);
    final smCard = tester.getRect(card);
    final smSwitcher = tester.getRect(switcher);
    expect(smCard.left, 24);
    expect(smCard.width, 592);
    expect(smSwitcher.width, 312);
    expect(
      smSwitcher.top,
      lessThan(tester.getRect(find.text('Appearance')).bottom + 40),
    );

    await pumpAt(const Size(390, 844), SkyColors.light);
    final mobileCard = tester.getRect(card);
    final mobileSwitcher = tester.getRect(switcher);
    expect(mobileCard.left, 16);
    expect(mobileCard.width, 348);
    expect(mobileSwitcher.left, 33);
    expect(mobileSwitcher.width, 314);
    expect(
      mobileSwitcher.top,
      greaterThan(
        tester.getRect(find.text('Follows your device theme.')).bottom,
      ),
    );
    final scrollbar = tester.widget<RawScrollbar>(find.byType(RawScrollbar));
    expect(scrollbar.thumbVisibility, isTrue);
  });

  testWidgets('SettingsController persists theme/API key and updates theme', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    final api = FakeSkyApi();
    final store = MemorySettingsStore();
    final controller = SettingsController(api, store);
    addTearDown(controller.dispose);
    await controller.load();

    await tester.pumpWidget(_ControllerHost(controller: controller));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.light,
    );
    expect(find.text('DeepSeek \u00b7 High'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(controller.themePreference, ThemePreference.dark);
    expect(store.theme, 'dark');
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.dark,
    );

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(controller.themePreference, ThemePreference.light);
    expect(store.theme, 'light');
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.light,
    );

    await tester.tap(find.byKey(const ValueKey('settings-model-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-model-museEmber')));
    await tester.pumpAndSettle();
    expect(controller.modelPreference, ChatModel.museEmber);
    expect(api.settings.model, ChatModel.museEmber);

    await tester.enterText(find.byType(TextField), '  sk-widget  ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('settings-save-key')));
    await tester.pumpAndSettle();
    expect(controller.apiKey, 'sk-widget');
    expect(store.apiKey, 'sk-widget');
    expect(find.text('API key saved on this device.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('settings-save-key')));
    await tester.pumpAndSettle();
    expect(controller.apiKey, '');
    expect(store.apiKey, '');
    expect(find.text('API key saved on this device.'), findsNothing);
  });

  testWidgets('theme loading shows the skeleton slot, not theme options', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    await tester.pumpWidget(
      testApp(
        SettingsScreen(
          theme: ThemePreference.system,
          onThemeChange: (_) {},
          themeLoading: true,
          onRetryTheme: () {},
          apiKey: '',
          onApiKeyChange: (_) {},
          model: ChatModel.deepseekFlash,
          onModelChange: (_) {},
          onBack: () {},
        ),
        colors: SkyColors.light,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-theme-loading')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-theme-switcher')), findsNothing);
    expect(find.text('System'), findsNothing);
  });

  testWidgets('theme error shows the error copy and Retry callback', (
    tester,
  ) async {
    _setViewport(tester, const Size(1280, 900));
    var retries = 0;
    await tester.pumpWidget(
      testApp(
        SettingsScreen(
          theme: ThemePreference.system,
          onThemeChange: (_) {},
          themeError: 'Could not load settings.',
          onRetryTheme: () => retries++,
          apiKey: '',
          onApiKeyChange: (_) {},
          model: ChatModel.deepseekFlash,
          onModelChange: (_) {},
          onBack: () {},
        ),
        colors: SkyColors.light,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load settings.'), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-theme-switcher')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('settings-theme-retry')));
    await tester.pump();
    expect(retries, 1);
  });
}
