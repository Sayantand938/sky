import 'dart:convert';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';
import '../domain/repositories.dart';
import '../domain/transaction.dart';

part 'finance_summarize.dart';
part 'finance_tool.dart';

class FinanceTools {
  FinanceTools(this._repository, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final TransactionRepository _repository;
  final DateTime Function() _now;

  List<AssistantTool> get tools => [FinanceTool(this)];

  static const List<String> _methodNames = [
    'cash',
    'online',
    'upi',
    'card',
    'other',
    'unspecified',
  ];

  DateTime _nowUtc() => _now().toUtc();

  Future<String> _run(Future<String> Function() action) async {
    try {
      return await action();
    } on TransactionValidationException catch (error) {
      return jsonEncode({'error': error.message});
    } on Object catch (error) {
      return jsonEncode({'error': error.toString()});
    }
  }

  String _requireId(Map<String, Object?> arguments) {
    final raw = arguments['id'];
    if (raw is! String || raw.trim().isEmpty) {
      throw const TransactionValidationException('id is required');
    }
    return raw.trim();
  }

  Future<String> _record(
    Map<String, Object?> arguments,
    TransactionType type,
  ) =>
      _run(() async {
        final amountMinor = FinanceRules.parseAmountMinor(
          arguments['amountMinor'],
        );
        final person = FinanceRules.normalizePerson(arguments['person']);
        final place = FinanceRules.normalizePlace(arguments['place']);
        final method = FinanceRules.parseMethod(arguments['method']);
        final description =
            FinanceRules.normalizeDescription(arguments['description']);
        final category =
            FinanceRules.normalizeCategory(arguments['category']) ??
                FinanceRules.inferCategory(
                  type: type,
                  description: description,
                );
        final tags = FinanceRules.normalizeTags(arguments['tags']);
        final now = _nowUtc();
        final rawOccurredAt = arguments['occurredAt'];
        final occurredAt = rawOccurredAt == null
            ? now
            : FinanceRules.parseTimestamp(rawOccurredAt, field: 'occurredAt');

        final transaction = FinanceTransaction(
          id: FinanceRules.generateId(now),
          type: type,
          amountMinor: amountMinor,
          category: category,
          person: person,
          place: place,
          method: method,
          description: description,
          tags: tags,
          occurredAt: occurredAt,
          deletedAt: null,
          createdAt: now,
          updatedAt: now,
        );
        await _repository.insert(transaction);
        return jsonEncode({'transaction': transaction.toJson()});
      });

  Future<String> _list(Map<String, Object?> arguments) => _run(() async {
        DateTime? parseOptional(String key) {
          final raw = arguments[key];
          if (raw == null) return null;
          return FinanceRules.parseTimestamp(raw, field: key);
        }

        final from = parseOptional('from');
        final to = parseOptional('to');
        if (from != null && to != null && from.isAfter(to)) {
          throw const TransactionValidationException(
            'from must not be after to',
          );
        }

        TransactionType? type;
        final rawType = arguments['type'];
        if (rawType != null) {
          type = FinanceRules.parseType(rawType);
        }

        String? optionalTrimmed(String key) {
          final raw = arguments[key];
          if (raw == null) return null;
          if (raw is! String) {
            throw TransactionValidationException('$key must be a string');
          }
          final trimmed = raw.trim();
          if (trimmed.isEmpty) {
            throw TransactionValidationException('$key cannot be empty');
          }
          return trimmed;
        }

        final rawCategory = optionalTrimmed('category');
        final category = rawCategory == null
            ? null
            : FinanceRules.normalizeCategory(rawCategory);
        final rawPerson = optionalTrimmed('person');
        final person =
            rawPerson == null ? null : FinanceRules.normalizePerson(rawPerson);
        final rawPlace = optionalTrimmed('place');
        final place =
            rawPlace == null ? null : FinanceRules.normalizePlace(rawPlace);

        PaymentMethod? method;
        final rawMethod = arguments['method'];
        if (rawMethod != null) {
          method = FinanceRules.parseMethod(rawMethod);
        }

        final tag = optionalTrimmed('tag');
        if (tag != null && tag.length > FinanceRules.maxTagLength) {
          throw const TransactionValidationException(
            'tag must be at most ${FinanceRules.maxTagLength} characters',
          );
        }

        var includeDeleted = false;
        final rawIncludeDeleted = arguments['includeDeleted'];
        if (rawIncludeDeleted != null) {
          if (rawIncludeDeleted is! bool) {
            throw const TransactionValidationException(
              'includeDeleted must be a boolean',
            );
          }
          includeDeleted = rawIncludeDeleted;
        }

        var limit = AppConfig.listDefaultLimit;
        final rawLimit = arguments['limit'];
        if (rawLimit != null) {
          if (rawLimit is! int) {
            throw const TransactionValidationException(
              'limit must be an integer',
            );
          }
          limit = rawLimit;
          if (limit < 1) limit = 1;
          if (limit > AppConfig.listMaxLimit) limit = AppConfig.listMaxLimit;
        }

        final transactions = await _repository.list(
          TransactionQuery(
            from: from,
            to: to,
            type: type,
            category: category,
            person: person,
            place: place,
            method: method,
            tag: tag,
            includeDeleted: includeDeleted,
            limit: limit,
          ),
        );
        return jsonEncode({
          'transactions':
              transactions.map((transaction) => transaction.toJson()).toList(),
          'count': transactions.length,
        });
      });

  Future<String> _update(Map<String, Object?> arguments) => _run(() async {
        final id = _requireId(arguments);
        final existing = await _repository.findById(id);
        if (existing == null) {
          return jsonEncode({'error': 'Transaction not found: $id'});
        }
        if (existing.isDeleted) {
          return jsonEncode({
            'error': 'Transaction is deleted; restore it first.',
          });
        }
        if (arguments.containsKey('type')) {
          throw const TransactionValidationException(
            'type is immutable and cannot be updated',
          );
        }

        var updated = existing;
        if (arguments.containsKey('amountMinor')) {
          updated = updated.copyWith(
            amountMinor: FinanceRules.parseAmountMinor(
              arguments['amountMinor'],
            ),
          );
        }
        if (arguments.containsKey('category')) {
          updated = updated.copyWith(
            category: FinanceRules.normalizeCategory(arguments['category']),
          );
        }
        if (arguments.containsKey('person')) {
          updated = updated.copyWith(
            person: FinanceRules.normalizePerson(arguments['person']),
          );
        }
        if (arguments.containsKey('place')) {
          updated = updated.copyWith(
            place: FinanceRules.normalizePlace(arguments['place']),
          );
        }
        if (arguments.containsKey('method')) {
          updated = updated.copyWith(
            method: FinanceRules.parseMethod(arguments['method']),
          );
        }
        if (arguments.containsKey('description')) {
          updated = updated.copyWith(
            description: FinanceRules.normalizeDescription(
              arguments['description'],
            ),
          );
        }
        if (arguments.containsKey('tags')) {
          updated = updated.copyWith(
            tags: FinanceRules.normalizeTags(arguments['tags']),
          );
        }
        if (arguments.containsKey('occurredAt')) {
          updated = updated.copyWith(
            occurredAt: FinanceRules.parseTimestamp(
              arguments['occurredAt'],
              field: 'occurredAt',
            ),
          );
        }
        updated = updated.copyWith(updatedAt: _nowUtc());
        await _repository.update(updated);
        return jsonEncode({'transaction': updated.toJson()});
      });

  Future<String> _delete(Map<String, Object?> arguments) => _run(() async {
        final id = _requireId(arguments);
        final existing = await _repository.findById(id);
        if (existing == null) {
          return jsonEncode({'error': 'Transaction not found: $id'});
        }
        if (existing.isDeleted) {
          return jsonEncode({
            'error': 'Transaction is already deleted: $id',
          });
        }
        final now = _nowUtc();
        await _repository.softDelete(id, now);
        return jsonEncode({
          'deleted': id,
          'deletedAt': FinanceRules.formatTimestamp(now),
          'transaction': existing
              .copyWith(deletedAt: now, updatedAt: now)
              .toJson(),
        });
      });

  Future<String> _restore(Map<String, Object?> arguments) => _run(() async {
        final id = _requireId(arguments);
        final existing = await _repository.findById(id);
        if (existing == null) {
          return jsonEncode({'error': 'Transaction not found: $id'});
        }
        if (!existing.isDeleted) {
          return jsonEncode({
            'error': 'Transaction is not deleted: $id',
          });
        }
        final now = _nowUtc();
        await _repository.restore(id, now);
        return jsonEncode({
          'restored': id,
          'transaction':
              existing.copyWith(deletedAt: null, updatedAt: now).toJson(),
        });
      });

  Future<String> _balance(Map<String, Object?> arguments) => _run(() async {
        DateTime? parseOptional(String key) {
          final raw = arguments[key];
          if (raw == null) return null;
          return FinanceRules.parseTimestamp(raw, field: key);
        }

        final from = parseOptional('from');
        final to = parseOptional('to');
        if (from != null && to != null && from.isAfter(to)) {
          throw const TransactionValidationException(
            'from must not be after to',
          );
        }
        final summary = await _repository.summary(from: from, to: to);
        final result = Map<String, Object?>.from(summary.toJson());
        if (from != null) {
          result['from'] = FinanceRules.formatTimestamp(from);
        }
        if (to != null) {
          result['to'] = FinanceRules.formatTimestamp(to);
        }
        return jsonEncode(result);
      });
}
