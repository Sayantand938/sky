part of 'finance_tools.dart';

class FinanceTool implements OperationTool {
  FinanceTool(this._library);

  final FinanceTools _library;

  static const List<String> _ops = [
    'record_expense',
    'record_income',
    'update',
    'delete',
    'restore',
    'list',
    'balance',
    'summarize',
  ];

  @override
  String get name => 'finance';

  @override
  String get description =>
      'Finance in INR with integer paise. Ops: record_expense/record_income '
      '(amountMinor required), update/delete/restore (id required), list '
      '(filters), balance (from/to), summarize (groupBy required: category, '
      'person, place, method, month, day; UTC buckets). On record, always '
      'pass category when one is obvious from the request (for example '
      'Food for lunch/groceries, Travel for cab/fuel, Salary for salary); '
      'an omitted category is inferred from description keywords when '
      'they match.';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'op': {
            'type': 'string',
            'enum': _ops,
            'description': 'Operation to perform.',
          },
          'id': {
            'type': 'string',
            'description': 'Transaction id for update/delete/restore.',
          },
          'amountMinor': {
            'type': 'integer',
            'description': 'Positive integer paise (₹250.50 = 25050).',
          },
          'category': {
            'type': ['string', 'null'],
            'description':
                'Category; always pass when obvious from the request '
                    '(e.g. Food for lunch/groceries, Travel for cab/fuel, '
                    'Salary for salary). On record, an omitted category is '
                    'inferred from description; null/blank clears on update.',
          },
          'person': {
            'type': ['string', 'null'],
            'description': 'Optional person or merchant.',
          },
          'place': {
            'type': ['string', 'null'],
            'description': 'Optional place.',
          },
          'method': {
            'type': 'string',
            'enum': FinanceTools._methodNames,
            'description': 'Optional payment method.',
          },
          'description': {
            'type': ['string', 'null'],
            'description': 'Optional description.',
          },
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'Optional tags.',
          },
          'occurredAt': {
            'type': 'string',
            'description': 'Optional ISO-8601 timestamp (UTC stored).',
          },
          'from': {
            'type': 'string',
            'description': 'Inclusive ISO-8601 lower bound on occurredAt.',
          },
          'to': {
            'type': 'string',
            'description': 'Exclusive ISO-8601 upper bound on occurredAt.',
          },
          'type': {
            'type': 'string',
            'enum': ['income', 'expense'],
            'description': 'Filter by transaction type.',
          },
          'tag': {
            'type': 'string',
            'description': 'Filter by exact tag.',
          },
          'includeDeleted': {
            'type': 'boolean',
            'description': 'Include soft-deleted rows (list only).',
          },
          'limit': {
            'type': 'integer',
            'description': 'Max rows (list default 50; summarize default 20).',
          },
          'groupBy': {
            'type': 'string',
            'enum': ['category', 'person', 'place', 'method', 'month', 'day'],
            'description': 'Summarize grouping (month/day are UTC).',
          },
        },
        'required': ['op'],
        'additionalProperties': false,
      };

  @override
  ToolEffect effectOf(Map<String, Object?> arguments) {
    switch (arguments['op']) {
      case 'record_expense':
      case 'record_income':
      case 'update':
      case 'restore':
        return ToolEffect.write;
      case 'delete':
        return ToolEffect.destructive;
      default:
        return ToolEffect.read;
    }
  }

  @override
  Future<String> call(Map<String, Object?> arguments) async {
    final rawOp = arguments['op'];
    final op = rawOp is String ? rawOp.trim() : '';
    switch (op) {
      case 'record_expense':
        return _library._record(arguments, TransactionType.expense);
      case 'record_income':
        return _library._record(arguments, TransactionType.income);
      case 'update':
        return _library._update(arguments);
      case 'delete':
        return _library._delete(arguments);
      case 'restore':
        return _library._restore(arguments);
      case 'list':
        return _library._list(arguments);
      case 'balance':
        return _library._balance(arguments);
      case 'summarize':
        return _library._summarize(arguments);
      default:
        return jsonEncode({
          'error': 'Unknown op $op; valid ops: ${_ops.join(', ')}',
        });
    }
  }
}
