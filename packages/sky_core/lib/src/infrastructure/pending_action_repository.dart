import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/pending_action.dart';
import '../domain/repositories.dart';
import 'database.dart';

PendingActionsCompanion pendingActionCompanion(PendingAction action) =>
    PendingActionsCompanion.insert(
      id: action.id,
      replyMessageId: action.replyMessageId,
      tool: action.tool,
      argumentsJson: jsonEncode(action.arguments),
      summary: action.summary,
      status: action.status.name,
      resultJson: Value(action.resultJson),
      createdAt: action.createdAt.toUtc().toIso8601String(),
      expiresAt: action.expiresAt.toUtc().toIso8601String(),
      resolvedAt: Value(action.resolvedAt?.toUtc().toIso8601String()),
    );

class DriftPendingActionRepository implements PendingActionRepository {
  DriftPendingActionRepository(this._db);

  final AppDatabase _db;

  PendingAction _toDomain(PendingActionRow row) {
    Map<String, Object?> arguments;
    try {
      final decoded = jsonDecode(row.argumentsJson);
      arguments = decoded is Map
          ? {for (final entry in decoded.entries) entry.key.toString(): entry.value}
          : <String, Object?>{};
    } on FormatException {
      arguments = <String, Object?>{};
    }
    return PendingAction(
      id: row.id,
      replyMessageId: row.replyMessageId,
      tool: row.tool,
      arguments: arguments,
      summary: row.summary,
      status: PendingActionStatus.values.byName(row.status),
      resultJson: row.resultJson,
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      expiresAt: DateTime.parse(row.expiresAt).toUtc(),
      resolvedAt:
          row.resolvedAt == null ? null : DateTime.parse(row.resolvedAt!).toUtc(),
    );
  }

  @override
  Future<void> insert(PendingAction action) async {
    await _db.into(_db.pendingActions).insert(
          pendingActionCompanion(action),
          mode: InsertMode.insertOrIgnore,
        );
  }

  @override
  Future<PendingAction?> findById(String id) async {
    final row = await (_db.select(_db.pendingActions)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<List<PendingAction>> listForMessages(List<String> messageIds) async {
    if (messageIds.isEmpty) return const [];
    final rows = await (_db.select(_db.pendingActions)
          ..where((t) => t.replyMessageId.isIn(messageIds))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    return rows.map(_toDomain).toList();
  }

  @override
  Future<void> resolve(
    String id,
    PendingActionStatus status,
    String? resultJson,
    DateTime at,
  ) async {
    await (_db.update(_db.pendingActions)..where((t) => t.id.equals(id))).write(
      PendingActionsCompanion(
        status: Value(status.name),
        resultJson: Value(resultJson),
        resolvedAt: Value(at.toUtc().toIso8601String()),
      ),
    );
  }
}
