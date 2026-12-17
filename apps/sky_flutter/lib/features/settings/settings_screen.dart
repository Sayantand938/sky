import 'package:flutter/foundation.dart';

import 'dart:ui' as ui;

import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart' show ChatModel;

import '../../shared/ui/sky_button.dart';
import '../../shared/ui/sky_card.dart';
import '../../shared/ui/sky_icon.dart';
import '../../shared/ui/sky_material_surface.dart';
import '../../shared/ui/sky_text_field.dart';
import '../../theme/app_theme.dart';
import '../../theme/breakpoints.dart';
import '../../theme/theme_preference.dart';
import 'settings_text.dart';

/// Web `SettingsScreenProps`, field for field.
///
/// Port of `apps/sky_web/src/features/settings/components/SettingsScreen.tsx`.
/// Android has no `opencode` CLI to fall back on, so it needs a key.
String get _apiKeyHint => defaultTargetPlatform == TargetPlatform.android
    ? 'Kept in secure storage on this device and sent to OpenCode Go with '
          'each message. Required to chat.'
    : 'Kept in this computer’s keyring and sent to OpenCode Go. Leave it '
          'empty to use the OpenCode login here.';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.theme,
    required this.onThemeChange,
    this.themeLoading = false,
    this.themeError,
    this.onRetryTheme,
    required this.apiKey,
    required this.onApiKeyChange,
    required this.model,
    required this.onModelChange,
    this.modelError,
    required this.onBack,
  });

  final ThemePreference theme;
  final ValueChanged<ThemePreference> onThemeChange;
  final bool themeLoading;
  final String? themeError;
  final VoidCallback? onRetryTheme;
  final String apiKey;
  final ValueChanged<String> onApiKeyChange;
  final ChatModel model;
  final ValueChanged<ChatModel> onModelChange;
  final String? modelError;
  final VoidCallback onBack;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

final _themeOptions = <_ThemeOptionSpec>[
  for (final value in ThemePreference.values)
    _ThemeOptionSpec(value, value.label, value.icon),
];

const _shortcuts = <({String label, String keys})>[
  (label: 'Send message', keys: 'Enter'),
  (label: 'Add a line', keys: 'Shift + Enter'),
  (label: 'Start a new chat', keys: '/new'),
];

class _ThemeOptionSpec {
  const _ThemeOptionSpec(this.value, this.label, this.icon);
  final ThemePreference value;
  final String label;
  final String icon;
}

class _MoveThemeIntent extends Intent {
  const _MoveThemeIntent(this.delta);
  final int delta;
}

class _SettingsScreenState extends State<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late final FocusNode _headingFocus;
  late final TextEditingController _keyController;
  late final ScrollController _scrollController;
  late final AnimationController _pageController;
  late final CurvedAnimation _pageCurve;

  FocusNode? _previousFocus;
  bool _showKey = false;
  bool _scrollable = false;

  @override
  void initState() {
    super.initState();
    _headingFocus = FocusNode(
      debugLabel: 'settings-heading',
      skipTraversal: true,
    );
    _keyController = TextEditingController(text: widget.apiKey);
    _scrollController = ScrollController();
    _pageController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _pageCurve = CurvedAnimation(
      parent: _pageController,
      curve: const Cubic(0.22, 1, 0.36, 1),
    );
    _previousFocus = FocusManager.instance.primaryFocus;
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _headingFocus.requestFocus();
    });
    _pageController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.value = 1;
    }
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.apiKey != widget.apiKey &&
        _keyController.text == oldWidget.apiKey) {
      _setDraft(widget.apiKey);
    }
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onBack();
      return true;
    }
    return false;
  }

  void _scheduleScrollableCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final scrollable = _scrollController.position.maxScrollExtent > 0;
      if (scrollable != _scrollable) {
        setState(() => _scrollable = scrollable);
      }
    });
  }

  void _setDraft(String value) {
    _keyController.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _saveKey() {
    final trimmed = _keyController.text.trim();
    if (trimmed == widget.apiKey) return;
    setState(() => _setDraft(trimmed));
    widget.onApiKeyChange(trimmed);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    final previous = _previousFocus;
    _pageCurve.dispose();
    _pageController.dispose();
    _keyController.dispose();
    _scrollController.dispose();
    _headingFocus.dispose();
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (previous.context != null && previous.context!.mounted) {
          previous.requestFocus();
        }
      });
    }
    super.dispose();
  }

  String get _themeDescription => switch (widget.theme) {
    ThemePreference.system => 'Follows your device theme.',
    ThemePreference.light => 'Always uses the light theme.',
    ThemePreference.dark => 'Always uses the dark theme.',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final isSm = context.atLeast(Breakpoints.sm);
    final bodyStyle = TextStyle(
      fontSize: 12,
      height: 1.625,
      color: colors.muted,
      fontWeight: FontWeight.w400,
    );
    final keyDraft = _keyController.text;
    final keyDirty = keyDraft.trim() != widget.apiKey;
    _scheduleScrollableCheck();
    final scrollbarGutter = _scrollable ? 10.0 : 0.0;

    return SkyMaterialSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(context, colors, isSm),
          Expanded(
            child: AnimatedBuilder(
              animation: _pageCurve,
              builder: (context, child) {
                final t = _pageCurve.value.clamp(0.0, 1.0);
                return Opacity(
                  opacity: t,
                  child: Transform.translate(
                    offset: Offset(0, 5 * (1 - t)),
                    child: child,
                  ),
                );
              },
              child: RawScrollbar(
                controller: _scrollController,
                thumbVisibility: _scrollable,
                thickness: 6,
                crossAxisMargin: 2,
                radius: const Radius.circular(999),
                thumbColor: colors.muted.withValues(alpha: 0.38),
                trackColor: Colors.transparent,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isSm ? 24 : 16,
                      isSm ? 32 : 24,
                      (isSm ? 24 : 16) + scrollbarGutter,
                      isSm ? 32 : 24,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 672),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildAppearanceCard(
                              context,
                              colors,
                              isSm,
                              bodyStyle,
                            ),
                            const SizedBox(height: 16),
                            _buildModelCard(context, colors, isSm, bodyStyle),
                            const SizedBox(height: 16),
                            _buildApiKeyCard(
                              context,
                              colors,
                              bodyStyle,
                              keyDirty,
                            ),
                            const SizedBox(height: 16),
                            _buildShortcutsCard(colors, bodyStyle),
                            const SizedBox(height: 16),
                            Padding(
                              key: const ValueKey('settings-footer'),
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                              child: _bodyText(
                                'Chats are stored on this device.',
                                bodyStyle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, SkyColors colors, bool isSm) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          key: const ValueKey('settings-header'),
          decoration: BoxDecoration(
            color: colors.canvas.withValues(alpha: 0.8),
            border: Border(
              bottom: BorderSide(
                color: colors.line.withValues(alpha: 0.7),
                width: 1,
              ),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isSm ? 24 : 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 672),
                  child: SizedBox(
                    height: 64,
                    child: Row(
                      children: [
                        SkyButton(
                          key: const ValueKey('settings-back'),
                          variant: SkyButtonVariant.ghost,
                          size: SkyButtonSize.iconSm,
                          semanticLabel: 'Back to chat',
                          onPressed: widget.onBack,
                          child: const SkyIcon(
                            'arrow-left',
                            size: 19,
                            strokeWidth: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Focus(
                            key: const ValueKey('settings-heading-focus'),
                            focusNode: _headingFocus,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: Semantics(
                                header: true,
                                child: CssTextBox(
                                  lineHeight: 16,
                                  sourceLineHeight: 16,
                                  fontSize: 16,
                                  child: Text(
                                    'Settings',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.ink,
                                      fontSize: 16,
                                      height: 1.0,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.16,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bodyText(String text, TextStyle style, {Key? key}) {
    return CssTextBox(
      key: key,
      lineHeight: 19.5,
      sourceLineHeight: 20,
      fontSize: 12,
      child: Text(text, overflow: TextOverflow.visible, style: style),
    );
  }

  Widget _sectionTitle(SkyColors colors, String title, {Key? key}) {
    return CssTextBox(
      key: key,
      lineHeight: 22.8,
      sourceLineHeight: 23,
      fontSize: 15.2,
      child: Text(
        title,
        overflow: TextOverflow.visible,
        style: TextStyle(
          color: colors.ink,
          fontSize: 15.2,
          height: 1.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.152,
        ),
      ),
    );
  }

  Widget _buildAppearanceCard(
    BuildContext context,
    SkyColors colors,
    bool isSm,
    TextStyle bodyStyle,
  ) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionTitle(
          colors,
          'Appearance',
          key: const ValueKey('h2-appearance'),
        ),
        const SizedBox(height: 4),
        _bodyText(
          _themeDescription,
          bodyStyle,
          key: const ValueKey('desc-appearance'),
        ),
      ],
    );
    final Widget switcher;
    if (widget.themeError != null) {
      switcher = Column(
        key: const ValueKey('settings-theme-error'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: _bodyText(
              widget.themeError!,
              bodyStyle,
              key: const ValueKey('settings-theme-error-copy'),
            ),
          ),
          const SizedBox(height: 8),
          SkyButton(
            key: const ValueKey('settings-theme-retry'),
            variant: SkyButtonVariant.secondary,
            label: 'Retry',
            onPressed: widget.onRetryTheme,
          ),
        ],
      );
    } else if (widget.themeLoading) {
      switcher = const SizedBox(
        key: ValueKey('settings-theme-loading'),
        height: 50,
        width: double.infinity,
      );
    } else {
      switcher = _ThemeSwitcher(
        theme: widget.theme,
        onThemeChange: widget.onThemeChange,
      );
    }

    return SkyCard(
      key: const ValueKey('settings-appearance-card'),
      child: isSm
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 272),
                      child: IntrinsicWidth(child: left),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(width: 312, child: switcher),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [left, const SizedBox(height: 16), switcher],
            ),
    );
  }

  Widget _buildModelCard(
    BuildContext context,
    SkyColors colors,
    bool isSm,
    TextStyle bodyStyle,
  ) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sectionTitle(colors, 'Model', key: const ValueKey('h2-model')),
        const SizedBox(height: 4),
        _bodyText(
          'Sky uses DeepSeek or Muse Ember for replies. Switch freely here.',
          bodyStyle,
          key: const ValueKey('desc-model'),
        ),
        if (widget.modelError != null) ...[
          const SizedBox(height: 4),
          _bodyText(
            widget.modelError!,
            bodyStyle,
            key: const ValueKey('settings-model-error-copy'),
          ),
        ],
      ],
    );
    final pill = _ModelSwitcher(
      model: widget.model,
      onModelChange: widget.onModelChange,
    );

    return SkyCard(
      key: const ValueKey('settings-model-card'),
      child: isSm
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 272),
                      child: IntrinsicWidth(child: left),
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(width: 312, child: pill),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [left, const SizedBox(height: 16), pill],
            ),
    );
  }

  Widget _buildApiKeyCard(
    BuildContext context,
    SkyColors colors,
    TextStyle bodyStyle,
    bool keyDirty,
  ) {
    return SkyCard(
      key: const ValueKey('settings-api-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionTitle(
            colors,
            'OpenCode Go API key',
            key: const ValueKey('h2-api'),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 576),
              child: _bodyText(
                _apiKeyHint,
                bodyStyle,
                key: const ValueKey('desc-api'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: SkyTextField(
                  key: const ValueKey('settings-api-key-field'),
                  controller: _keyController,
                  hintText: 'Paste your OpenCode API key',
                  obscureText: !_showKey,
                  semanticLabel: 'OpenCode Go API key',
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _saveKey(),
                  trailing: Transform.translate(
                    offset: const Offset(1, 0),
                    child: SkyButton(
                      key: const ValueKey('settings-toggle-key'),
                      variant: SkyButtonVariant.ghost,
                      size: SkyButtonSize.icon,
                      semanticLabel: _showKey ? 'Hide API key' : 'Show API key',
                      onPressed: () => setState(() => _showKey = !_showKey),
                      child: SkyIcon(
                        _showKey ? 'eye-off' : 'eye',
                        size: 16,
                        strokeWidth: 2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SkyButton(
                key: const ValueKey('settings-save-key'),
                variant: SkyButtonVariant.secondary,
                onPressed: keyDirty ? _saveKey : null,
                label: 'Save',
              ),
            ],
          ),
          if (widget.apiKey.isNotEmpty && !keyDirty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _bodyText('API key saved on this device.', bodyStyle),
            ),
        ],
      ),
    );
  }

  Widget _buildShortcutsCard(SkyColors colors, TextStyle bodyStyle) {
    final dtStyle = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: colors.muted,
    );
    final kbdStyle = TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: colors.ink,
    );
    return SkyCard(
      key: const ValueKey('settings-shortcuts-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _sectionTitle(
            colors,
            'Shortcuts',
            key: const ValueKey('h2-shortcuts'),
          ),
          const SizedBox(height: 4),
          _bodyText(
            'Keyboard controls and commands for the conversation.',
            bodyStyle,
            key: const ValueKey('desc-shortcuts'),
          ),
          const SizedBox(height: 16),
          Container(
            key: const ValueKey('settings-shortcuts-list'),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < _shortcuts.length; i++)
                  Container(
                    key: ValueKey('settings-shortcut-row-$i'),
                    decoration: BoxDecoration(
                      border: i < _shortcuts.length - 1
                          ? Border(bottom: BorderSide(color: colors.line))
                          : null,
                    ),
                    padding: const EdgeInsets.only(top: 12, bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _shortcuts[i].label,
                            key: ValueKey('dt$i'),
                            style: dtStyle,
                          ),
                        ),
                        const Spacer(),
                        const SizedBox(width: 16),
                        Container(
                          key: ValueKey('settings-shortcut-kbd-$i'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface3,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.line),
                          ),
                          child: Text(_shortcuts[i].keys, style: kbdStyle),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSwitcher extends StatefulWidget {
  const _ThemeSwitcher({required this.theme, required this.onThemeChange});

  final ThemePreference theme;
  final ValueChanged<ThemePreference> onThemeChange;

  @override
  State<_ThemeSwitcher> createState() => _ThemeSwitcherState();
}

class _ThemeSwitcherState extends State<_ThemeSwitcher> {
  late final List<FocusNode> _focusNodes;
  int? _hoveredIndex;
  int? _pressedIndex;
  int? _focusVisibleIndex;

  int get _selectedIndex {
    final index = _themeOptions.indexWhere((o) => o.value == widget.theme);
    return index < 0 ? 0 : index;
  }

  @override
  void initState() {
    super.initState();
    _focusNodes = List.generate(
      _themeOptions.length,
      (i) =>
          FocusNode(debugLabel: 'theme-option-${_themeOptions[i].value.name}'),
    );
    _syncTraversal();
  }

  @override
  void didUpdateWidget(_ThemeSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme != widget.theme) _syncTraversal();
  }

  void _syncTraversal() {
    final selected = _selectedIndex;
    for (var i = 0; i < _focusNodes.length; i++) {
      _focusNodes[i].skipTraversal = i != selected;
    }
  }

  void _selectAt(int index, {bool moveFocus = false}) {
    widget.onThemeChange(_themeOptions[index].value);
    if (moveFocus) _focusNodes[index].requestFocus();
  }

  void _move(int delta, int fromIndex) {
    final next =
        (fromIndex + delta + _themeOptions.length) % _themeOptions.length;
    _selectAt(next, moveFocus: true);
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final positionDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final colorDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);
    final pressDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 120);
    final selectedIndex = _selectedIndex;
    final switcherBackground = colors.isDark
        ? Color.alphaBlend(
            colors.surface3.withValues(alpha: 0.62),
            colors.surface2,
          )
        : colors.surface3;
    final thumbBackground = colors.isDark ? colors.surface3 : colors.surface2;
    final thumbBorder = colors.isDark ? colors.lineStrong : colors.line;

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Appearance',
      child: Container(
        key: const ValueKey('settings-theme-switcher'),
        decoration: BoxDecoration(
          color: switcherBackground,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: colors.line.withValues(alpha: 0.85)),
        ),
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          height: 40,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / _themeOptions.length;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedPositioned(
                    duration: positionDuration,
                    curve: Curves.easeOut,
                    left: selectedIndex * itemWidth,
                    top: 0,
                    bottom: 0,
                    width: itemWidth,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          color: thumbBackground,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: thumbBorder),
                          boxShadow: colors.elevation1,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < _themeOptions.length; i++)
                        SizedBox(
                          key: ValueKey(
                            'theme-option-${_themeOptions[i].value.name}',
                          ),
                          width: itemWidth,
                          height: 40,
                          child: _buildOption(
                            context,
                            colors,
                            i,
                            colorDuration,
                            pressDuration,
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildOption(
    BuildContext context,
    SkyColors colors,
    int index,
    Duration colorDuration,
    Duration pressDuration,
  ) {
    final spec = _themeOptions[index];
    final selected = spec.value == widget.theme;
    final hovered = _hoveredIndex == index;
    final color = selected || hovered ? colors.ink : colors.muted;
    final focusVisible = _focusVisibleIndex == index;

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: spec.label,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      onTap: () => _selectAt(index),
      child: FocusableActionDetector(
        focusNode: _focusNodes[index],
        enabled: true,
        mouseCursor: SystemMouseCursors.click,
        onFocusChange: (focused) {
          if (!focused && _focusVisibleIndex == index) {
            setState(() => _focusVisibleIndex = null);
          }
        },
        onShowFocusHighlight: (value) {
          if (value != (_focusVisibleIndex == index)) {
            setState(() {
              if (value) {
                _focusVisibleIndex = index;
              } else if (_focusVisibleIndex == index) {
                _focusVisibleIndex = null;
              }
            });
          }
        },
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.arrowRight): _MoveThemeIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowLeft): _MoveThemeIntent(-1),
          SingleActivator(LogicalKeyboardKey.arrowDown): _MoveThemeIntent(1),
          SingleActivator(LogicalKeyboardKey.arrowUp): _MoveThemeIntent(-1),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _selectAt(index);
              return null;
            },
          ),
          _MoveThemeIntent: CallbackAction<_MoveThemeIntent>(
            onInvoke: (intent) {
              _move(intent.delta, index);
              return null;
            },
          ),
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hoveredIndex = index),
          onExit: (_) {
            if (_hoveredIndex == index) {
              setState(() => _hoveredIndex = null);
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _selectAt(index),
            onTapDown: (_) => setState(() => _pressedIndex = index),
            onTapUp: (_) {
              if (_pressedIndex == index) {
                setState(() => _pressedIndex = null);
              }
            },
            onTapCancel: () {
              if (_pressedIndex == index) {
                setState(() => _pressedIndex = null);
              }
            },
            child: AnimatedScale(
              scale: _pressedIndex == index ? 0.98 : 1.0,
              duration: pressDuration,
              curve: const Cubic(0.2, 0, 0, 1),
              child: CustomPaint(
                foregroundPainter: _FocusRingPainter(
                  visible: focusVisible,
                  color: colors.ink,
                  radius: 999,
                ),
                child: AnimatedDefaultTextStyle(
                  duration: colorDuration,
                  curve: Curves.ease,
                  style: DefaultTextStyle.of(context).style.merge(
                    TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SkyIcon(spec.icon, size: 15, strokeWidth: 2),
                          const SizedBox(width: 6),
                          Text(spec.label, maxLines: 1, softWrap: false),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({
    required this.visible,
    required this.color,
    required this.radius,
  });

  final bool visible;
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!visible || size.isEmpty) return;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height).inflate(3);
    final clampedRadius = radius > rect.shortestSide / 2
        ? rect.shortestSide / 2
        : radius;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(clampedRadius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) =>
      oldDelegate.visible != visible ||
      oldDelegate.color != color ||
      oldDelegate.radius != radius;
}

class _ModelOptionSpec {
  const _ModelOptionSpec(this.value, this.label, this.semanticsLabel);

  final ChatModel value;
  final String label;
  final String semanticsLabel;
}

final _modelOptions = <_ModelOptionSpec>[
  const _ModelOptionSpec(
    ChatModel.deepseekFlash,
    'DeepSeek \u00b7 High',
    'DeepSeek V4.1 Flash 1214, high reasoning',
  ),
  const _ModelOptionSpec(
    ChatModel.museEmber,
    'Muse Ember \u00b7 XHigh',
    'Muse Ember 1.1, xhigh reasoning',
  ),
];

class _ModelSwitcher extends StatefulWidget {
  const _ModelSwitcher({required this.model, required this.onModelChange});

  final ChatModel model;
  final ValueChanged<ChatModel> onModelChange;

  @override
  State<_ModelSwitcher> createState() => _ModelSwitcherState();
}

class _ModelSwitcherState extends State<_ModelSwitcher> {
  bool _open = false;

  _ModelOptionSpec get _selected {
    for (final option in _modelOptions) {
      if (option.value == widget.model) return option;
    }
    return _modelOptions.first;
  }

  void _toggle() => setState(() => _open = !_open);

  void _select(_ModelOptionSpec spec) {
    setState(() => _open = false);
    widget.onModelChange(spec.value);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sky;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: 'Model: ${_selected.semanticsLabel}',
          onTap: _toggle,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Container(
              key: const ValueKey('settings-model-dropdown'),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  colors.surface3.withValues(alpha: 0.6),
                  colors.surface2,
                ),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.line),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _selected.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.ink,
                          fontSize: 14,
                          height: 20 / 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: duration,
                    curve: Curves.easeOut,
                    child: SkyIcon(
                      'chevron-down',
                      size: 16,
                      strokeWidth: 2,
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _open
              ? Container(
                  margin: const EdgeInsets.only(top: 8),
                  decoration: BoxDecoration(
                    color: colors.surface2,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _modelOptions.length; i++) ...[
                        if (i > 0)
                          Container(
                            height: 1,
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            color: colors.line.withValues(alpha: 0.6),
                          ),
                        _buildRow(_modelOptions[i], colors),
                      ],
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildRow(_ModelOptionSpec spec, SkyColors colors) {
    final selected = spec.value == widget.model;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: spec.semanticsLabel,
      checked: selected,
      inMutuallyExclusiveGroup: true,
      onTap: () => _select(spec),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(spec),
        child: Container(
          key: ValueKey('settings-model-${spec.value.name}'),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          color: selected ? colors.surface3.withValues(alpha: 0.6) : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? colors.ink : colors.muted,
                    fontSize: 13,
                    height: 20 / 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                SkyIcon('check', size: 16, strokeWidth: 2, color: colors.ink),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
