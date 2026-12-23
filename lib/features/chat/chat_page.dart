import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../theme/app_theme.dart';
import '../../ui/ui.dart';
import '../settings/settings_page.dart';

/// Chat screen with Sky — a Material 3 messaging UI.
///
/// **The conversation state lives in the injected [ChatDriver]** —
/// the single source of truth shared with every other frontend. This
/// screen keeps NO message mirror: it renders [ChatDriver.session]
/// and drives it (send, /new, /cls, briefing). Its only local state
/// is ephemeral UI: the typing indicator, the stagger-reveal queue
/// (human texting rhythm), input focus and scroll.
///
/// While a reply is in flight the typing indicator shows; failures
/// surface as a SnackBar (AGENTS.md rule 3). `/new` starts a fresh
/// session (the old one stays saved on disk); `/cls` and `/clear`
/// wipe the conversation — screen and context — but keep the same
/// session. Sending either command never hits the backend. The
/// driver's epoch guard discards in-flight replies that land after a
/// clear, so a stale reply can never repopulate the screen.
///
/// The screen composes kit components only — no raw Material leaf
/// widgets, no hardcoded style constants (AGENTS.md rule 5).
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.preset,
    required this.onPresetChanged,
    required this.engine,
    required this.driver,
    this.onOpenReport,
  });

  /// The app-wide theme preset — owned by SkyApp, passed down by
  /// constructor (never globals); handed to the settings page.
  final AppThemePreset preset;
  final ValueChanged<AppThemePreset> onPresetChanged;

  /// The engine contract — settings (the settings page reads and
  /// saves through it) and the BYOK onboarding check. Never
  /// infrastructure directly (AGENTS.md rule 2).
  final SkyEngine engine;

  /// The conversation driver — the single source of truth for
  /// messages, compaction state and persistence.
  final ChatDriver driver;

  /// Opens a report file Sky sent ([[report:name.html]] marker
  /// bubbles render as file cards). Returns null on success or an
  /// error message to show in a SnackBar. Null disables the Open
  /// button (tests).
  final Future<String?> Function(String fileName)? onOpenReport;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  /// In-flight sends (the driver serializes them; the indicator
  /// shows while any is pending).
  int _pendingReplies = 0;

  /// UI bookkeeping generation — bumped by /new and /cls so the
  /// continuation of a stale send never touches the counters.
  int _uiGeneration = 0;

  /// Stagger reveal: ids of Sky messages not yet shown, in append
  /// order. Pure UI state — the messages themselves already live in
  /// the driver's session (and on disk).
  final List<int> _hiddenIds = [];
  Timer? _staggerTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    // Sky initiates a fresh, empty session with a proactive
    // briefing — agentic, not just reactive. A restored conversation
    // gets no briefing. Without an API key (BYOK onboarding) there
    // is nothing to call, so her first message is the hint instead.
    if (widget.driver.session.messages.isEmpty) {
      if (_byokHint() case final hint?) {
        unawaited(widget.driver.addSkyMessage(hint));
      } else {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_fetchBriefing()),
        );
      }
    }
  }

  /// The BYOK onboarding hint — a LIVE engine with no key yet. The
  /// engine is the source of truth for settings, so the hint is
  /// computed here rather than mirrored through the app shell.
  String? _byokHint() {
    if (!widget.engine.isLive ||
        widget.engine.settings.apiKey.trim().isNotEmpty) {
      return null;
    }
    return 'hey — i run on your own mistral api key (byok, bring '
        'your own key). nothing is embedded in this app. tap '
        'the gear icon up top, paste your key, hit save — '
        'then we can talk. it stays on this device.';
  }

  /// Asks the driver for Sky's proactive session briefing. Failures
  /// stay silent on launch — the error is still a typed
  /// [ChatFailure]; this path simply doesn't nag, and she speaks
  /// when the user says hi.
  Future<void> _fetchBriefing() async {
    try {
      final message = await widget.driver.fetchBriefing();
      if (!mounted || message == null) return;
      setState(() {});
      _scrollToBottom();
    } on ChatFailure {
      return;
    }
  }

  /// Pressing `/` anywhere on the chat screen focuses the message
  /// box (desktop convention, e.g. GitHub or Discord). Returns false
  /// — letting the key through — when the box already has focus (so
  /// `/` types into the message normally) or when another route
  /// (settings) is on top.
  bool _onHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.slash) {
      return false;
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    if (_inputFocusNode.hasFocus) {
      return false;
    }
    _inputFocusNode.requestFocus();
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _staggerTimer?.cancel();
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (_isNewCommand(trimmed)) {
      _startNewSession();
      _inputController.clear();
      _inputFocusNode.requestFocus();
      return;
    }
    if (_isClearCommand(trimmed)) {
      _clearChat();
      _inputController.clear();
      _inputFocusNode.requestFocus();
      return;
    }
    final generation = _uiGeneration;
    setState(() => _pendingReplies++);
    // driver.send appends the user message SYNCHRONOUSLY (before its
    // first await) — this rebuild shows it immediately, no local
    // mirror needed.
    final pending = widget.driver.send(trimmed);
    _inputController.clear();
    // Keep focus in the message box after sending — tapping the send
    // button steals it, and continuous chatting should not need a
    // re-tap on the field every time.
    _inputFocusNode.requestFocus();
    _scrollToBottom();
    unawaited(_awaitReply(pending, generation));
  }

  /// Human texting rhythm — extra bubbles land a beat after the
  /// first, like someone actually typing the next text.
  static const Duration _partDelay = Duration(milliseconds: 600);

  /// Awaits one send's reply flow. The driver has already appended
  /// the Sky messages to the session (and persisted them); this only
  /// schedules their staggered reveal and maintains the typing
  /// indicator. Stale flows (cleared mid-flight) return no messages
  /// and — guarded by the UI generation — never touch the counters.
  Future<void> _awaitReply(
    Future<List<ChatMessage>> pending,
    int generation,
  ) async {
    try {
      final appended = await pending;
      if (!mounted || generation != _uiGeneration) return;
      setState(() {
        _pendingReplies--;
        // The first bubble lands with the reply; the rest queue for
        // the stagger reveal.
        _hiddenIds.addAll(appended.skip(1).map((m) => m.id));
      });
      _startStagger();
      _scrollToBottom();
    } on ChatFailure catch (failure) {
      if (!mounted || generation != _uiGeneration) return;
      setState(() => _pendingReplies--);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    }
  }

  /// Reveals queued bubbles one per beat until none are hidden.
  void _startStagger() {
    if (_hiddenIds.isEmpty) return;
    _staggerTimer?.cancel();
    _staggerTimer = Timer.periodic(_partDelay, (_) {
      if (!mounted || _hiddenIds.isEmpty) {
        _staggerTimer?.cancel();
        return;
      }
      setState(() => _hiddenIds.removeAt(0));
      _scrollToBottom();
    });
  }

  /// `/cls` and `/clear` wipe the conversation — screen and context —
  /// but keep the same session (unlike `/new`).
  static bool _isClearCommand(String text) {
    final command = text.toLowerCase();
    return command == '/cls' || command == '/clear';
  }

  /// `/new` starts a fresh session: the current one stays saved on
  /// disk and this one begins empty.
  static bool _isNewCommand(String text) =>
      text.toLowerCase() == '/new';

  /// Resets the ephemeral UI state both commands share. The driver
  /// mutates the session synchronously (epoch bump + fresh/cleared
  /// session) before its first await, so the rebuild right after
  /// shows the cleared screen immediately; its persist follows.
  void _resetUi() {
    _uiGeneration++;
    _pendingReplies = 0;
    _staggerTimer?.cancel();
    _hiddenIds.clear();
  }

  void _startNewSession() {
    _resetUi();
    unawaited(widget.driver.newSession());
    setState(() {});
  }

  void _clearChat() {
    _resetUi();
    unawaited(widget.driver.clear());
    setState(() {});
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        0, // reverse: true — offset 0 is the bottom
        duration: AppTokens.durationBase,
        curve: Curves.easeOut,
      );
    });
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          preset: widget.preset,
          onPresetChanged: widget.onPresetChanged,
          engine: widget.engine,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final skyTyping = _pendingReplies > 0;
    final typingOffset = skyTyping ? 1 : 0;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              child: Text(
                'S',
                style: TextStyle(color: scheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(width: AppTokens.spaceSm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sky', style: textTheme.titleMedium),
                Text(
                  'Online',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          AppIconButton(
            icon: Icons.settings,
            tooltip: 'Settings',
            filled: false,
            onPressed: _openSettings,
          ),
          const SizedBox(width: AppTokens.spaceSm),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildMessageList(typingOffset, skyTyping)),
            _buildComposer(),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(int typingOffset, bool skyTyping) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    // The one and only message source — the driver's session, minus
    // the bubbles still queued for the stagger reveal.
    final messages = widget.driver.session.messages
        .where((m) => !_hiddenIds.contains(m.id))
        .toList();

    if (messages.isEmpty && !skyTyping) {
      return Center(
        child: Text(
          'No messages yet — say hi to Sky!',
          style: textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTokens.spaceMd,
        vertical: AppTokens.spaceSm,
      ),
      itemCount: messages.length + typingOffset,
      itemBuilder: (context, index) {
        if (skyTyping && index == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: AppTokens.spaceSm),
            child: AppTypingIndicator(),
          );
        }
        final message =
            messages[messages.length - 1 - (index - typingOffset)];
        final reportName = message.author == MessageAuthor.sky
            ? parseReportMarker(message.text)
            : null;
        return Padding(
          key: ValueKey(message.id),
          padding: const EdgeInsets.only(bottom: AppTokens.spaceSm),
          child: reportName != null
              ? AppFileCard(
                  fileName: reportName,
                  onOpen: widget.onOpenReport == null
                      ? null
                      : () async {
                          final error = await widget.onOpenReport!(
                            reportName,
                          );
                          if (error != null && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(error)),
                            );
                          }
                        },
                )
              : AppBubble(
                  text: message.text,
                  isMine: message.author == MessageAuthor.me,
                ),
        );
      },
    );
  }

  Widget _buildComposer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.spaceMd,
        AppTokens.spaceSm,
        AppTokens.spaceMd,
        AppTokens.spaceSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppInput(
              controller: _inputController,
              focusNode: _inputFocusNode,
              hintText: 'Message Sky',
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
              borderRadius: AppTokens.radiusMd,
            ),
          ),
          const SizedBox(width: AppTokens.spaceSm),
          AppIconButton(
            // BMP codepoint on purpose: non-BMP MaterialIcons
            // codepoints (e.g. send_rounded, 0xf0147) render as the
            // wrong glyph on Linux desktop (flutter/flutter#132122).
            icon: Icons.send,
            tooltip: 'Send',
            borderRadius: AppTokens.radiusMd,
            onPressed: () => _send(_inputController.text),
          ),
        ],
      ),
    );
  }
}
