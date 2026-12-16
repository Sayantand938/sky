import 'dart:convert';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';
import '../domain/repositories.dart';
import '../domain/session.dart';

part 'timer_tool.dart';

class SessionTools {
  SessionTools(this._repository, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final SessionRepository _repository;
  final DateTime Function() _now;

  List<AssistantTool> get tools => [TimerTool(this)];

  DateTime _nowUtc() => _now().toUtc();

  Future<String> _run(Future<String> Function() action) async {
    try {
      return await action();
    } on SessionValidationException catch (error) {
      return jsonEncode({'error': error.message});
    } on Object catch (error) {
      return jsonEncode({'error': error.toString()});
    }
  }

  String _requireId(Map<String, Object?> arguments) {
    final raw = arguments['id'];
    if (raw is! String || raw.trim().isEmpty) {
      throw const SessionValidationException('id is required');
    }
    return raw.trim();
  }

  Future<String> _start(Map<String, Object?> arguments) => _run(() async {
        final description =
            SessionRules.normalizeDescription(arguments['description']);
        final category =
            SessionRules.normalizeCategory(arguments['category']);
        final tags = SessionRules.normalizeTags(arguments['tags']);
        final now = _nowUtc();
        final rawStartedAt = arguments['startedAt'];
        final startedAt = rawStartedAt == null
            ? now
            : SessionRules.parseTimestamp(rawStartedAt, field: 'startedAt');

        final active = await _repository.findActive();
        if (active != null) {
          return jsonEncode({
            'error':
                'An active session already exists (id ${active.id}). Stop it before starting another.',
          });
        }

        final session = Session(
          id: SessionRules.generateId(now),
          startedAt: startedAt,
          description: description,
          category: category,
          tags: tags,
          createdAt: now,
          updatedAt: now,
        );
        await _repository.insert(session);
        return jsonEncode({'session': session.toJson()});
      });

  Future<String> _stop(Map<String, Object?> arguments) => _run(() async {
        final rawId = arguments['id'];
        String? id;
        if (rawId != null) {
          if (rawId is! String) {
            throw const SessionValidationException('id must be a string');
          }
          final trimmed = rawId.trim();
          if (trimmed.isEmpty) {
            throw const SessionValidationException('id cannot be empty');
          }
          id = trimmed;
        }

        final Session? session =
            id == null ? await _repository.findActive() : await _repository.findById(id);
        if (session == null) {
          return jsonEncode({
            'error': id == null
                ? 'No active session to stop.'
                : 'Session not found: $id',
          });
        }
        if (session.stoppedAt != null) {
          return jsonEncode({
            'error': 'Session ${session.id} is already stopped.',
          });
        }
        final now = _nowUtc();
        if (now.isBefore(session.startedAt)) {
          return jsonEncode({'error': 'stop time is before start time'});
        }
        final updated = session.copyWith(stoppedAt: now, updatedAt: now);
        await _repository.update(updated);
        return jsonEncode({'session': updated.toJson()});
      });

  Future<String> _update(Map<String, Object?> arguments) => _run(() async {
        final id = _requireId(arguments);
        final existing = await _repository.findById(id);
        if (existing == null) {
          return jsonEncode({'error': 'Session not found: $id'});
        }
        var updated = existing;

        if (arguments.containsKey('description')) {
          updated = updated.copyWith(
            description:
                SessionRules.normalizeDescription(arguments['description']),
          );
        }
        if (arguments.containsKey('category')) {
          updated = updated.copyWith(
            category: SessionRules.normalizeCategory(arguments['category']),
          );
        }
        if (arguments.containsKey('tags')) {
          updated = updated.copyWith(
            tags: SessionRules.normalizeTags(arguments['tags']),
          );
        }
        if (arguments.containsKey('startedAt')) {
          updated = updated.copyWith(
            startedAt: SessionRules.parseTimestamp(
              arguments['startedAt'],
              field: 'startedAt',
            ),
          );
        }
        if (arguments.containsKey('stoppedAt')) {
          final rawStoppedAt = arguments['stoppedAt'];
          updated = updated.copyWith(
            stoppedAt: rawStoppedAt == null
                ? null
                : SessionRules.parseTimestamp(
                    rawStoppedAt,
                    field: 'stoppedAt',
                  ),
          );
        }
        final finalStoppedAt = updated.stoppedAt;
        if (finalStoppedAt != null &&
            finalStoppedAt.isBefore(updated.startedAt)) {
          return jsonEncode({'error': 'stop time is before start time'});
        }
        final now = _nowUtc();
        updated = updated.copyWith(updatedAt: now);
        await _repository.update(updated);
        return jsonEncode({'session': updated.toJson()});
      });

  Future<String> _list(Map<String, Object?> arguments) => _run(() async {
        DateTime? parseOptional(String key) {
          final raw = arguments[key];
          if (raw == null) return null;
          return SessionRules.parseTimestamp(raw, field: key);
        }

        final from = parseOptional('from');
        final to = parseOptional('to');
        if (from != null && to != null && from.isAfter(to)) {
          throw const SessionValidationException('from must not be after to');
        }

        String? category;
        final rawCategory = arguments['category'];
        if (rawCategory != null) {
          if (rawCategory is! String) {
            throw const SessionValidationException('category must be a string');
          }
          final trimmed = rawCategory.trim();
          if (trimmed.isEmpty) {
            throw const SessionValidationException('category cannot be empty');
          }
          category = SessionRules.normalizeCategory(trimmed);
        }

        String? tag;
        final rawTag = arguments['tag'];
        if (rawTag != null) {
          if (rawTag is! String) {
            throw const SessionValidationException('tag must be a string');
          }
          final trimmed = rawTag.trim();
          if (trimmed.isEmpty) {
            throw const SessionValidationException('tag cannot be empty');
          }
          if (trimmed.length > SessionRules.maxTagLength) {
            throw const SessionValidationException(
              'tag must be at most ${SessionRules.maxTagLength} characters',
            );
          }
          tag = trimmed;
        }

        var activeOnly = false;
        final rawActiveOnly = arguments['activeOnly'];
        if (rawActiveOnly != null) {
          if (rawActiveOnly is! bool) {
            throw const SessionValidationException(
              'activeOnly must be a boolean',
            );
          }
          activeOnly = rawActiveOnly;
        }

        var limit = AppConfig.listDefaultLimit;
        final rawLimit = arguments['limit'];
        if (rawLimit != null) {
          if (rawLimit is! int) {
            throw const SessionValidationException('limit must be an integer');
          }
          limit = rawLimit;
          if (limit < 1) limit = 1;
          if (limit > AppConfig.listMaxLimit) limit = AppConfig.listMaxLimit;
        }

        final sessions = await _repository.list(
          SessionQuery(
            from: from,
            to: to,
            category: category,
            tag: tag,
            activeOnly: activeOnly,
            limit: limit,
          ),
        );
        return jsonEncode({
          'sessions': sessions.map((session) => session.toJson()).toList(),
        });
      });

  Future<String> _delete(Map<String, Object?> arguments) => _run(() async {
        final id = _requireId(arguments);
        final existing = await _repository.findById(id);
        if (existing == null) {
          return jsonEncode({'error': 'Session not found: $id'});
        }
        await _repository.delete(id);
        return jsonEncode({
          'deleted': id,
          'session': existing.toJson(),
        });
      });
}
