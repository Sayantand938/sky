import 'package:drift/drift.dart';

import '../domain/config.dart';
import '../domain/repositories.dart';
import '../domain/session.dart';
import 'database.dart';
import 'row_codec.dart';

class DriftSessionRepository implements SessionRepository {
  DriftSessionRepository(this._db);

  final AppDatabase _db;

  Session _toDomain(SessionRow row) => Session(
        id: row.id,
        startedAt: DateTime.parse(row.startedAt).toUtc(),
        stoppedAt:
            row.stoppedAt == null ? null : DateTime.parse(row.stoppedAt!).toUtc(),
        description: row.description,
        category: row.category,
        tags: decodeTags(row.tags),
        createdAt: DateTime.parse(row.createdAt).toUtc(),
        updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      );

  @override
  Future<Session?> findActive() async {
    final row = await (_db.select(_db.sessions)
          ..where((t) => t.stoppedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.startedAt),
            (t) => OrderingTerm.desc(t.id),
          ])
          ..limit(1))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<Session?> findById(String id) async {
    final row = await (_db.select(_db.sessions)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : _toDomain(row);
  }

  @override
  Future<List<Session>> list(SessionQuery query) async {
    final select = _db.select(_db.sessions);
    if (query.from != null) {
      final from = SessionRules.formatTimestamp(query.from!);
      select.where((t) => t.startedAt.isBiggerOrEqualValue(from));
    }
    if (query.to != null) {
      final to = SessionRules.formatTimestamp(query.to!);
      select.where((t) => t.startedAt.isSmallerThanValue(to));
    }
    if (query.category != null) {
      select.where((t) => t.category.equals(query.category!));
    }
    if (query.activeOnly) {
      select.where((t) => t.stoppedAt.isNull());
    }
    select.orderBy([
      (t) => OrderingTerm.desc(t.startedAt),
      (t) => OrderingTerm.desc(t.id),
    ]);

    var sessions = (await select.get()).map(_toDomain).toList();

    if (query.tag != null) {
      final tag = query.tag!.trim();
      if (tag.isEmpty) return [];
      sessions = sessions.where((s) => s.tags.contains(tag)).toList();
    }

    final limit = query.limit <= 0
        ? AppConfig.listDefaultLimit
        : (query.limit > AppConfig.listMaxLimit
            ? AppConfig.listMaxLimit
            : query.limit);
    return sessions.take(limit).toList();
  }

  @override
  Future<void> insert(Session session) async {
    await _db.into(_db.sessions).insert(
          SessionsCompanion.insert(
            id: session.id,
            startedAt: SessionRules.formatTimestamp(session.startedAt),
            stoppedAt: Value(formatNullableTimestamp(session.stoppedAt)),
            description: Value(session.description),
            category: Value(session.category),
            tags: Value(encodeTags(session.tags)),
            createdAt: SessionRules.formatTimestamp(session.createdAt),
            updatedAt: SessionRules.formatTimestamp(session.updatedAt),
          ),
        );
  }

  @override
  Future<void> update(Session session) async {
    await (_db.update(_db.sessions)
          ..where((t) => t.id.equals(session.id)))
        .write(
      SessionsCompanion(
        startedAt: Value(SessionRules.formatTimestamp(session.startedAt)),
        stoppedAt: Value(formatNullableTimestamp(session.stoppedAt)),
        description: Value(session.description),
        category: Value(session.category),
        tags: Value(encodeTags(session.tags)),
        createdAt: Value(SessionRules.formatTimestamp(session.createdAt)),
        updatedAt: Value(SessionRules.formatTimestamp(session.updatedAt)),
      ),
    );
  }

  @override
  Future<void> delete(String id) async {
    await (_db.delete(_db.sessions)..where((t) => t.id.equals(id))).go();
  }
}
