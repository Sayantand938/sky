import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:sky_core/sky_core.dart';

import '../../data/client_id.dart';
import '../../data/sky_api.dart';

/// Port of web `useChat`: conversation state over the embedded facade stream.
class ChatController extends ChangeNotifier {
  ChatController(this._api, {bool autoLoad = true}) {
    if (autoLoad) unawaited(refresh());
  }

  final SkyApi _api;

  /// Current API key from Settings, passed through to the engine.
  String apiKey = '';

  List<ChatMessage> messages = const [];
  int totalMessages = 0;
  bool isLoading = true;
  String? loadError;
  bool isSending = false;
  ApiFailure? sendError;
  String? busyActionId;

  ChatContract get contract => _api.contract;

  bool _disposed = false;
  bool _sending = false;
  bool _actionBusy = false;
  ({String text, String id})? _pending;
  String _streamText = '';
  String? _pendingReplyId;
  StreamSubscription<SkyChatEvent>? _subscription;
  bool _frameScheduled = false;
  int _frameToken = 0;

  Future<void> refresh() async {
    if (_disposed) return;
    isLoading = true;
    loadError = null;
    sendError = null;
    notifyListeners();
    try {
      final page = await _api.loadChat();
      if (_disposed) return;
      messages = page.messages;
      totalMessages = page.totalMessages;
      loadError = null;
    } on ApiFailure catch (failure) {
      if (_disposed) return;
      loadError = failure.message;
    } on Object {
      if (_disposed) return;
      loadError = 'Could not load the conversation.';
    } finally {
      if (!_disposed) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  void _scheduleFrameFlush() {
    if (_frameScheduled) return;
    _frameScheduled = true;
    final token = ++_frameToken;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frameScheduled = false;
      if (_disposed || token != _frameToken) return;
      _flushPendingText();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _cancelFrameFlush() {
    _frameToken++;
    _frameScheduled = false;
  }

  void _flushPendingText() {
    final replyId = _pendingReplyId;
    if (replyId == null) return;
    _setMessageText(replyId, _streamText);
  }

  void _setMessageText(String id, String text) {
    var changed = false;
    final next = <ChatMessage>[];
    for (final message in messages) {
      if (message.id == id && message.text != text) {
        next.add(message.copyWith(text: text));
        changed = true;
      } else {
        next.add(message);
      }
    }
    if (changed) {
      messages = next;
      notifyListeners();
    }
  }

  void _mergeSentExchange(SentExchange sent) {
    final byId = <String, ChatMessage>{
      for (final message in messages) message.id: message,
      sent.exchange.userMessage.id: sent.exchange.userMessage,
      sent.exchange.replyMessage.id: sent.exchange.replyMessage,
    };
    final next = [for (final message in messages) byId[message.id] ?? message];
    if (!messages.any((m) => m.id == sent.exchange.userMessage.id)) {
      next.add(sent.exchange.userMessage);
    }
    if (!messages.any((m) => m.id == sent.exchange.replyMessage.id)) {
      next.add(sent.exchange.replyMessage);
    }
    messages = next;
    totalMessages = sent.totalMessages;
  }

  void _applyAction(ActionResponse response) {
    final next = <ChatMessage>[];
    for (final message in messages) {
      if (!message.actions.any((a) => a.id == response.action.id)) {
        next.add(message);
        continue;
      }
      next.add(
        message.copyWith(
          actions: [
            for (final action in message.actions)
              action.id == response.action.id ? response.action : action,
          ],
        ),
      );
    }
    final message = response.message;
    if (message != null && !next.any((m) => m.id == message.id)) {
      next.add(message);
    }
    messages = next;
    totalMessages = response.totalMessages;
  }

  Future<bool> send(String text) async {
    if (_sending) return false;
    _sending = true;
    isSending = true;
    sendError = null;
    notifyListeners();

    final id = _pending?.text == text ? _pending!.id : newClientId();
    _pending = (text: text, id: id);
    // Client-only streaming placeholder; the server owns the real reply id.
    final replyId = 'pending-reply-$id';
    _streamText = '';
    _pendingReplyId = replyId;

    final trimmed = text.trim();
    if (trimmed.isNotEmpty) {
      final exists = messages.any((m) => m.id == id);
      if (!exists) {
        final now = DateTime.now().toUtc();
        messages = [
          ...messages,
          ChatMessage(
            id: id,
            role: MessageRole.user,
            text: trimmed,
            createdAt: now,
          ),
          ChatMessage(
            id: replyId,
            role: MessageRole.bot,
            text: '',
            createdAt: now,
          ),
        ];
        notifyListeners();
      }
    }

    var applied = false;
    final completer = Completer<bool>();

    void cleanup() {
      _cancelFrameFlush();
      _streamText = '';
      _pendingReplyId = null;
      if (trimmed.isNotEmpty) {
        final next = messages
            .where((m) => m.id != id && m.id != replyId)
            .toList();
        if (next.length != messages.length) {
          messages = next;
          notifyListeners();
        }
      }
    }

    void applySent(SentExchange sent) {
      applied = true;
      _pending = null;
      _cancelFrameFlush();
      _pendingReplyId = null;
      messages = messages.where((m) => m.id != replyId).toList();
      _mergeSentExchange(sent);
      notifyListeners();
    }

    void finish() {
      if (!completer.isCompleted) completer.complete(applied);
    }

    void handleEvent(SkyChatEvent event) {
      switch (event) {
        case SkyChatStatus():
          break;
        case SkyChatDelta(:final text):
          _streamText += text;
          _scheduleFrameFlush();
        case SkyChatReset():
          _cancelFrameFlush();
          _streamText = '';
          _setMessageText(replyId, '');
        case SkyChatDone(:final sent):
          applySent(sent);
        case SkyChatError(:final failure):
          cleanup();
          sendError = failure;
          notifyListeners();
      }
    }

    try {
      final stream = _api.sendMessage(id: id, text: text, apiKey: apiKey);
      _subscription = stream.listen(
        handleEvent,
        onError: (Object error, StackTrace stack) {
          if (!applied) {
            cleanup();
            sendError = const ApiFailure(500, 'Something went wrong.');
            notifyListeners();
          }
        },
        onDone: () {
          if (!applied && sendError == null) {
            cleanup();
            sendError = const ApiFailure(500, 'Something went wrong.');
            notifyListeners();
          }
          _subscription = null;
          finish();
        },
        cancelOnError: false,
      );
      final result = await completer.future;
      return result;
    } on ApiFailure catch (failure) {
      cleanup();
      sendError = failure;
      notifyListeners();
      return false;
    } on Object {
      cleanup();
      sendError = const ApiFailure(500, 'Something went wrong.');
      notifyListeners();
      return false;
    } finally {
      _cancelFrameFlush();
      _sending = false;
      if (!_disposed) {
        isSending = false;
        notifyListeners();
      }
    }
  }

  Future<bool> newChat() async {
    if (_sending) return false;
    _sending = true;
    isSending = true;
    sendError = null;
    notifyListeners();
    try {
      final cleared = await _api.clearConversation();
      if (_disposed) return false;
      _pending = null;
      messages = cleared.messages;
      totalMessages = cleared.totalMessages;
      notifyListeners();
      return true;
    } on ApiFailure catch (failure) {
      if (!_disposed) {
        sendError = failure;
        notifyListeners();
      }
      return false;
    } on Object {
      if (!_disposed) {
        sendError = const ApiFailure(500, 'Something went wrong.');
        notifyListeners();
      }
      return false;
    } finally {
      _sending = false;
      if (!_disposed) {
        isSending = false;
        notifyListeners();
      }
    }
  }

  Future<bool> confirmAction(String actionId) =>
      _runAction(actionId, _api.confirmAction);

  Future<bool> cancelAction(String actionId) =>
      _runAction(actionId, _api.cancelAction);

  Future<bool> _runAction(
    String actionId,
    Future<ActionResponse> Function(String id) request,
  ) async {
    if (_actionBusy) return false;
    _actionBusy = true;
    busyActionId = actionId;
    sendError = null;
    notifyListeners();
    try {
      final response = await request(actionId);
      if (_disposed) return false;
      _applyAction(response);
      notifyListeners();
      return true;
    } on ApiFailure catch (failure) {
      if (!_disposed) {
        sendError = failure;
        notifyListeners();
      }
      return false;
    } on Object {
      if (!_disposed) {
        sendError = const ApiFailure(500, 'Something went wrong.');
        notifyListeners();
      }
      return false;
    } finally {
      _actionBusy = false;
      if (!_disposed) {
        busyActionId = null;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _subscription = null;
    _cancelFrameFlush();
    super.dispose();
  }
}
