part of 'finance_tools.dart';

extension FinanceSummarize on FinanceTools {
  Future<String> _summarize(Map<String, Object?> arguments) => _run(() async {
        const groupBys = [
          'category',
          'person',
          'place',
          'method',
          'month',
          'day',
        ];
        final rawGroupBy = arguments['groupBy'];
        if (rawGroupBy is! String ||
            !groupBys.contains(rawGroupBy.trim().toLowerCase())) {
          throw const TransactionValidationException(
            'groupBy must be one of: category, person, place, method, month, day',
          );
        }
        final groupBy = rawGroupBy.trim().toLowerCase();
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
        var limit = AppConfig.summarizeDefaultLimit;
        final rawLimit = arguments['limit'];
        if (rawLimit != null) {
          if (rawLimit is! int) {
            throw const TransactionValidationException(
              'limit must be an integer',
            );
          }
          limit = rawLimit;
          if (limit < 1) limit = 1;
          if (limit > AppConfig.summarizeMaxLimit) {
            limit = AppConfig.summarizeMaxLimit;
          }
        }
        final summary = await _repository.summarize(
          from: from,
          to: to,
          type: type,
          groupBy: groupBy,
          limit: limit,
        );
        return jsonEncode({
          'groupBy': summary.groupBy,
          'columns': ['key', 'count', 'totalMinor'],
          'rows': [
            for (final row in summary.rows)
              {
                'key': row.key,
                'count': row.count,
                'totalMinor': row.totalMinor,
              },
          ],
          'totalMinor': summary.totalMinor,
          'truncated': summary.truncated,
        });
      });
}
