import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';

import 'data/settings_store.dart';
import 'data/sky_api.dart';
import 'features/chat/chat_controller.dart';
import 'features/chat/chat_screen.dart';
import 'features/settings/settings_controller.dart';
import 'features/settings/settings_screen.dart';
import 'shared/backend.dart';
import 'shared/ui/sky_brand_badge.dart';
import 'shared/ui/sky_button.dart';
import 'shared/ui/sky_material_surface.dart';
import 'shared/ui/sky_icon.dart';
import 'theme/app_theme.dart';
import 'theme/theme_preference.dart';

class SkyApp extends StatefulWidget {
  const SkyApp({super.key, this.openBackend, this.settingsStore});

  final Future<SkyApi> Function()? openBackend;
  final SettingsStore? settingsStore;

  @override
  State<SkyApp> createState() => _SkyAppState();
}

class _SkyAppState extends State<SkyApp> with WidgetsBindingObserver {
  SkyApi? _api;
  ChatController? _chat;
  SettingsController? _settings;
  Object? _openError;
  bool _opening = true;
  bool _showSettings = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  Future<void> _open() async {
    if (mounted) {
      setState(() {
        _opening = true;
        _openError = null;
      });
    }
    try {
      final api = await (widget.openBackend?.call() ?? openSkyApi());
      if (!mounted) {
        await api.close();
        return;
      }
      final settings = SettingsController(
        api,
        widget.settingsStore ?? DeviceSettingsStore(),
      );
      final chat = ChatController(api);
      settings.addListener(() {
        chat.apiKey = settings.apiKey;
      });
      unawaited(settings.load());
      setState(() {
        _api = api;
        _settings = settings;
        _chat = chat;
        _opening = false;
        _openError = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _openError = error;
        _opening = false;
      });
    }
  }

  Future<void> _closeResources() async {
    if (_closing) return;
    _closing = true;
    final chat = _chat;
    final settings = _settings;
    final api = _api;
    _chat = null;
    _settings = null;
    _api = null;
    chat?.dispose();
    settings?.dispose();
    if (api != null) {
      try {
        await api.close();
      } on Object {
        // Best effort on exit.
      }
    }
    _closing = false;
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await _closeResources();
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final chat = _chat;
    final settings = _settings;
    final api = _api;
    chat?.dispose();
    settings?.dispose();
    if (api != null) unawaited(api.close());
    super.dispose();
  }

  MaterialApp _materialApp(ThemePreference preference, Widget home) {
    return MaterialApp(
      title: 'Sky',
      debugShowCheckedModeBanner: false,
      theme: skyThemeData(SkyColors.light),
      darkTheme: skyThemeData(SkyColors.dark),
      themeMode: skyThemeMode(preference),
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
      home: home,
    );
  }

  Widget _home(SettingsController settings, ChatController chat) {
    // Settings is not a pushed route, so the system Back gesture would close
    // the app without this.
    return PopScope(
      canPop: !_showSettings,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _showSettings = false);
      },
      child: _screens(settings, chat),
    );
  }

  Widget _screens(SettingsController settings, ChatController chat) {
    return IndexedStack(
      index: _showSettings ? 1 : 0,
      children: [
        ListenableBuilder(
          listenable: chat,
          builder: (context, _) => ChatScreen(
            isLoading: chat.isLoading,
            loadError: chat.loadError,
            onRetry: chat.refresh,
            messages: chat.messages,
            totalMessages: chat.totalMessages,
            contract: chat.contract,
            isSending: chat.isSending,
            sendError: chat.sendError,
            busyActionId: chat.busyActionId,
            onConfirmAction: chat.confirmAction,
            onCancelAction: chat.cancelAction,
            onSend: chat.send,
            onNew: chat.newChat,
            onOpenSettings: () => setState(() => _showSettings = true),
          ),
        ),
        if (_showSettings)
          SettingsScreen(
            theme: settings.themePreference,
            onThemeChange: (value) {
              unawaited(settings.setThemePreference(value));
            },
            themeLoading: settings.themeLoading,
            themeError: settings.themeError,
            onRetryTheme: () {
              unawaited(settings.retryTheme());
            },
            apiKey: settings.apiKey,
            onApiKeyChange: (value) {
              unawaited(settings.setApiKey(value));
            },
            model: settings.modelPreference,
            onModelChange: (value) {
              unawaited(settings.setModelPreference(value));
            },
            modelError: settings.modelError,
            onBack: () => setState(() => _showSettings = false),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final chat = _chat;
    if (_opening || settings == null || chat == null) {
      // Build the startup screen under a temporary app theme so tokens
      // resolve before the stored theme preference has loaded.
      return Builder(
        builder: (context) => _materialApp(
          ThemePreference.system,
          Builder(
            builder: (context) {
              final colors = context.sky;
              return SkyMaterialSurface(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _opening
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SkyBrandBadge(
                                size: 56,
                                logoSize: 32,
                                elevation: 2,
                              ),
                              const SizedBox(height: 20),
                              Text(
                                'Opening Sky…',
                                style: TextStyle(
                                  color: colors.ink,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SkyIcon(
                                'wifi-off',
                                size: 22,
                                color: colors.muted,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Sky could not start.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.ink,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.48,
                                ),
                              ),
                              const SizedBox(height: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 384,
                                ),
                                child: Text(
                                  _openError?.toString() ?? 'Unknown error.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: colors.muted,
                                    fontSize: 14,
                                    height: 1.6,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              SkyButton(
                                variant: SkyButtonVariant.primary,
                                onPressed: _open,
                                label: 'Retry',
                              ),
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        chat.apiKey = settings.apiKey;
        return _materialApp(settings.themePreference, _home(settings, chat));
      },
    );
  }
}
