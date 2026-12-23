import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import '../../theme/app_theme.dart';
import '../../ui/ui.dart';
import '../settings/settings_page.dart';

/// Chat screen with Sky — a Material 3 messaging UI.
///
/// Replies come from the injected [SkyBackend] — the Mistral API in
/// production, a fake in tests (AGENTS.md rule 2). While a reply is
/// in flight the typing indicator shows; failures surface as a
/// SnackBar (AGENTS.md rule 3).
///
/// Sessions: [initialMessages] restores a persisted session on
/// launch; every change is reported through [onMessagesChanged] so
/// the app shell can save it. `/new` starts a fresh session (the old
/// one stays saved on disk) via [onNewSession]; `/cls` and `/clear`
/// wipe the conversation — screen and context — but keep the same
/// session. Sending either command never hits the backend.
///
/// The screen composes kit components only — no raw Material leaf
/// widgets, no hardcoded style constants (AGENTS.md rule 5).
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.preset,
    required this.onPresetChanged,
    required this.backend,
    required this.settings,
    required this.onSettingsSaved,
    this.initialMessages = const [],
    required this.onMessagesChanged,
    required this.onNewSession,
    this.initialCompactionSummary,
    this.initialCompactedUpToIndex = 0,
    this.onCompactionChanged,
    this.onOpenReport,
    this.byokHint,
    this.compactionTriggerTokens = defaultCompactionTriggerTokens,
    this.compactionTailTokens = defaultCompactionTailTokens,
  });

  /// The app-wide theme preset — owned by SkyApp, passed down by
  /// constructor (never globals); handed to the settings page.
  final AppThemePreset preset;
  final ValueChanged<AppThemePreset> onPresetChanged;

  /// The backend contract — never infrastructure directly
  /// (AGENTS.md rule 2).
  final SkyBackend backend;

  /// The AI configuration — handed to the settings page, which
  /// reports edits back through [onSettingsSaved].
  final SkySettings settings;
  final ValueChanged<SkySettings> onSettingsSaved;

  /// Messages of the session being restored (empty for a fresh one).
  final List<ChatMessage> initialMessages;

  /// Called with the full message list after every change (send,
  /// reply, briefing, clear) — the app shell persists the session.
  final ValueChanged<List<ChatMessage>> onMessagesChanged;

  /// Called when `/new` is entered — the app shell rotates to a
  /// fresh session before the cleared list is reported.
  final VoidCallback onNewSession;

  /// Compaction state of the session being restored (null/0 for a
  /// fresh one) — see ChatSession.compactionSummary.
  final String? initialCompactionSummary;
  final int initialCompactedUpToIndex;

  /// Called whenever the compaction state changes (a compaction
  /// ran, or /cls//new reset it) — the app shell persists it with
  /// the session. Null keeps compaction in memory only (tests).
  final void Function(String? summary, int compactedUpToIndex)?
      onCompactionChanged;

  /// Opens a report file Sky sent ([[report:name.html]] marker
  /// bubbles render as file cards). Returns null on success or an
  /// error message to show in a SnackBar. Null disables the Open
  /// button (tests).
  final Future<String?> Function(String fileName)? onOpenReport;

  /// BYOK onboarding hint — when non-null, a fresh (empty) session
  /// opens with this as Sky's first message instead of fetching a
  /// briefing (there is no key to call the API with yet). The app
  /// shell passes it only on the real-backend path with an empty
  /// key; tests and keyed sessions leave it null.
  final String? byokHint;

  /// History tokens (estimated) that trigger compaction of the
  /// oldest messages into a running summary. Injectable so tests
  /// can use a tiny trigger; defaults to
  /// [defaultCompactionTriggerTokens].
  final int compactionTriggerTokens;

  /// Verbatim tokens kept when compaction fires. Defaults to
  /// [defaultCompactionTailTokens].
  final int compactionTailTokens;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final List<ChatMessage> _messages = [];
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  int _nextId = 1;
  int _pendingReplies = 0;
  int _generation = 0;
  bool _skyTyping = false;

  /// Compaction state — the running summary of folded-away messages
  /// and how many leading messages it covers. Persisted with the
  /// session via [ChatPage.onCompactionChanged].
  String? _compactionSummary;
  int _compactedUpToIndex = 0;
  bool _compacting = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    // Restore the persisted session, if any.
    _messages.addAll(widget.initialMessages);
    _compactionSummary = widget.initialCompactionSummary;
    _compactedUpToIndex = widget.initialCompactedUpToIndex.clamp(
      0,
      _messages.length,
    );
    if (_messages.isNotEmpty) {
      _nextId =
          _messages.map((m) => m.id).reduce((a, b) => a > b ? a : b) + 1;
    }
    // Sky initiates a fresh, empty session with a proactive
    // briefing — agentic, not just reactive. A restored conversation
    // gets no briefing. Without an API key (BYOK onboarding) there
    // is nothing to call, so her first message is the hint instead.
    if (_messages.isEmpty) {
      final hint = widget.byokHint;
      if (hint != null) {
        _messages.add(
          ChatMessage(
            id: _nextId++,
            author: MessageAuthor.sky,
            text: hint,
            sentAt: DateTime.now(),
          ),
        );
        _notifyChanged();
      } else {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_fetchBriefing()),
        );
      }
    }
  }

  /// Reports the current message list to the app shell for
  /// persistence.
  void _notifyChanged() =>
      widget.onMessagesChanged(List.of(_messages));

  /// Asks the backend for Sky's proactive session briefing and
  /// appends it as her first message. Failures stay silent on
  /// launch — the error is still a typed [ChatFailure]; this path
  /// simply doesn't nag, and she speaks when the user says hi.
  Future<void> _fetchBriefing() async {
    final generation = _generation;
    final String text;
    try {
      text = await widget.backend.briefing();
    } on ChatFailure {
      return;
    }
    if (!mounted || generation != _generation) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _messages.add(
        ChatMessage(
          id: _nextId++,
          author: MessageAuthor.sky,
          text: trimmed,
          sentAt: DateTime.now(),
        ),
      );
    });
    _notifyChanged();
    _scrollToBottom();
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
    setState(() {
      _messages.add(
        ChatMessage(
          id: _nextId++,
          author: MessageAuthor.me,
          text: trimmed,
          sentAt: DateTime.now(),
        ),
      );
      _pendingReplies++;
      _skyTyping = true;
    });
    _notifyChanged();
    _inputController.clear();
    // Keep focus in the message box after sending — tapping the send
    // button steals it, and continuous chatting should not need a
    // re-tap on the field every time.
    _inputFocusNode.requestFocus();
    _scrollToBottom();
    unawaited(_fetchReply());
  }

  /// Human texting rhythm — extra bubbles land a beat after the
  /// first, like someone actually typing the next text.
  static const Duration _partDelay = Duration(milliseconds: 600);

  /// A bubble that is exactly a report marker —
  /// `[[report:filename.html]]` — renders as a file card instead of
  /// a text bubble (Sky includes the marker after write_report_file).
  static final RegExp _reportMarker =
      RegExp(r'^\s*\[\[report:([^\[\]]+)\]\]\s*$');

  /// Reply text → bubbles. Unlike plain [splitReply], a report
  /// marker on its own line always becomes its own bubble — even
  /// when Sky forgets the ||| delimiter before it.
  static List<String> _replyParts(String reply) {
    final parts = <String>[];
    for (final part in splitReply(reply)) {
      final buffer = StringBuffer();
      for (final line in part.split('\n')) {
        if (_reportMarker.hasMatch(line)) {
          if (buffer.isNotEmpty) {
            parts.add(buffer.toString().trim());
            buffer.clear();
          }
          parts.add(line.trim());
        } else {
          buffer.writeln(line);
        }
      }
      if (buffer.isNotEmpty) parts.add(buffer.toString().trim());
    }
    return parts.where((p) => p.isNotEmpty).toList();
  }

  /// Asks the backend for Sky's reply to the conversation so far and
  /// appends it. Multi-part replies (split on [messageDelimiter])
  /// arrive as separate bubbles with a short stagger. Failures
  /// surface as a SnackBar (AGENTS.md rule 3).
  Future<void> _fetchReply() async {
    final generation = _generation;
    try {
      // Memory compaction: when the not-yet-compacted history grows
      // past the trigger, fold the oldest messages into a running
      // summary (one extra model call, rare) and send only the
      // verbatim tail plus the summary. The full history stays on
      // screen and on disk — compaction only affects what is sent.
      if (!_compacting) {
        final plan = planCompaction(
          _messages,
          compactedUpToIndex: _compactedUpToIndex,
          triggerTokens: widget.compactionTriggerTokens,
          tailTokens: widget.compactionTailTokens,
        );
        if (plan != null) {
          _compacting = true;
          try {
            final summary = await widget.backend.summarizeHistory(
              plan.toSummarize,
              previousSummary: _compactionSummary,
            );
            if (!mounted || generation != _generation) return;
            setState(() {
              _compactionSummary = summary;
              _compactedUpToIndex = plan.splitIndex;
            });
            widget.onCompactionChanged
                ?.call(summary, plan.splitIndex);
          } finally {
            _compacting = false;
          }
        }
      }
      // Snapshot — the user may keep typing while this is in flight.
      final history = List<ChatMessage>.of(
        _messages.sublist(_compactedUpToIndex),
      );
      final reply = await widget.backend.replyTo(
        history,
        earlierSummary: _compactionSummary,
      );
      if (!mounted || generation != _generation) return;
      final parts = _replyParts(reply);
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) {
          await Future<void>.delayed(_partDelay);
          if (!mounted || generation != _generation) return;
        }
        setState(() {
          _messages.add(
            ChatMessage(
              id: _nextId++,
              author: MessageAuthor.sky,
              text: parts[i],
              sentAt: DateTime.now(),
            ),
          );
        });
        _scrollToBottom();
      }
      setState(() {
        _pendingReplies--;
        _skyTyping = _pendingReplies > 0;
      });
      _notifyChanged();
    } on ChatFailure catch (failure) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _pendingReplies--;
        _skyTyping = _pendingReplies > 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    }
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

  /// Clears the screen and the context, then rotates the session.
  /// The generation counter makes in-flight replies stale, so a reply
  /// landing after the reset is discarded instead of repopulating the
  /// screen.
  void _startNewSession() {
    widget.onNewSession();
    setState(() {
      _messages.clear();
      _generation++;
      _pendingReplies = 0;
      _skyTyping = false;
      _resetCompaction();
    });
    _notifyChanged();
    widget.onCompactionChanged?.call(null, 0);
  }

  /// Clears the screen and the context. The generation counter makes
  /// in-flight replies stale, so a reply landing after the clear is
  /// discarded instead of repopulating the screen.
  void _clearChat() {
    setState(() {
      _messages.clear();
      _generation++;
      _pendingReplies = 0;
      _skyTyping = false;
      _resetCompaction();
    });
    _notifyChanged();
    widget.onCompactionChanged?.call(null, 0);
  }

  void _resetCompaction() {
    _compactionSummary = null;
    _compactedUpToIndex = 0;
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
          settings: widget.settings,
          onSettingsSaved: widget.onSettingsSaved,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final typingOffset = _skyTyping ? 1 : 0;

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
            Expanded(child: _buildMessageList(typingOffset)),
            _buildComposer(),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(int typingOffset) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (_messages.isEmpty && !_skyTyping) {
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
      itemCount: _messages.length + typingOffset,
      itemBuilder: (context, index) {
        if (_skyTyping && index == 0) {
          return const Padding(
            padding: EdgeInsets.only(bottom: AppTokens.spaceSm),
            child: AppTypingIndicator(),
          );
        }
        final message =
            _messages[_messages.length - 1 - (index - typingOffset)];
        final reportMatch = message.author == MessageAuthor.sky
            ? _reportMarker.firstMatch(message.text)
            : null;
        return Padding(
          key: ValueKey(message.id),
          padding: const EdgeInsets.only(bottom: AppTokens.spaceSm),
          child: reportMatch != null
              ? AppFileCard(
                  fileName: reportMatch.group(1)!,
                  onOpen: widget.onOpenReport == null
                      ? null
                      : () async {
                          final error = await widget.onOpenReport!(
                            reportMatch.group(1)!,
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
