import 'dart:math';

enum PendingActionStatus { pending, confirmed, cancelled, expired, failed }

class PendingAction {
  const PendingAction({
    required this.id,
    required this.replyMessageId,
    required this.tool,
    required this.arguments,
    required this.summary,
    required this.status,
    this.resultJson,
    required this.createdAt,
    required this.expiresAt,
    this.resolvedAt,
  });

  final String id;
  final String replyMessageId;
  final String tool;
  final Map<String, Object?> arguments;
  final String summary;
  final PendingActionStatus status;
  final String? resultJson;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? resolvedAt;

  bool get isPending => status == PendingActionStatus.pending;

  Map<String, Object?> toJson() => {
        'id': id,
        'summary': summary,
        'status': status.name,
        'expiresAt': expiresAt.toUtc().toIso8601String(),
      };

  PendingAction copyWith({
    String? replyMessageId,
    PendingActionStatus? status,
    String? resultJson,
    DateTime? resolvedAt,
  }) =>
      PendingAction(
        id: id,
        replyMessageId: replyMessageId ?? this.replyMessageId,
        tool: tool,
        arguments: arguments,
        summary: summary,
        status: status ?? this.status,
        resultJson: resultJson ?? this.resultJson,
        createdAt: createdAt,
        expiresAt: expiresAt,
        resolvedAt: resolvedAt ?? this.resolvedAt,
      );
}

/// Allocated in memory while a turn runs; persisted with the exchange.
class ParkedAction {
  const ParkedAction({
    required this.id,
    required this.tool,
    required this.arguments,
    required this.summary,
    required this.expiresAt,
  });

  final String id;
  final String tool;
  final Map<String, Object?> arguments;
  final String summary;
  final DateTime expiresAt;

  PendingAction toPending({
    required String replyMessageId,
    required DateTime createdAt,
  }) =>
      PendingAction(
        id: id,
        replyMessageId: replyMessageId,
        tool: tool,
        arguments: arguments,
        summary: summary,
        status: PendingActionStatus.pending,
        createdAt: createdAt,
        expiresAt: expiresAt,
      );
}

abstract interface class ActionParker {
  Future<ParkedAction> park(String tool, Map<String, Object?> arguments);
}

final _actionRandom = Random.secure();

String generateActionId(DateTime now) {
  final micros = now.toUtc().microsecondsSinceEpoch;
  final bytes = List<int>.generate(4, (_) => _actionRandom.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'action_${micros.toRadixString(36)}_$hex';
}
