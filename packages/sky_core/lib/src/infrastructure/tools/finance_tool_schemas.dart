// Finance tool schemas.
// Execution lives in finance_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _addFinanceEntryTool = {
  'type': 'function',
  'function': {
    'name': 'add_finance_entry',
    'description': 'Log an expense or income. Use when the user '
        'mentions spending or earning money.',
    'parameters': {
      'type': 'object',
      'properties': {
        'type': {'type': 'string', 'enum': ['expense', 'income']},
        'amount': {
          'type': 'number',
          'description': 'Positive amount',
        },
        'category': {
          'type': 'string',
          'description': 'e.g. "food", "transport", "salary"',
        },
        'date': {
          'type': 'string',
          'description':
              'When it happened, YYYY-MM-DD (default: today)',
        },
        'note': {'type': 'string', 'description': 'Optional note'},
        'currency': {
          'type': 'string',
          'description': 'Currency code (default: INR)',
        },
      },
      'required': ['type', 'amount', 'category'],
    },
  },
};

const Map<String, Object?> _listFinanceEntriesTool = {
  'type': 'function',
  'function': {
    'name': 'list_finance_entries',
    'description': 'List finance entries. Pass date for a single '
        'day, or from+to for a range (YYYY-MM-DD); with neither, '
        'lists today. Optional type and category filters. Capped '
        'at 50 entries.',
    'parameters': {
      'type': 'object',
      'properties': {
        'date': {
          'type': 'string',
          'description': 'Single day, YYYY-MM-DD',
        },
        'from': {
          'type': 'string',
          'description': 'Range start, YYYY-MM-DD (pass with to)',
        },
        'to': {
          'type': 'string',
          'description': 'Range end, YYYY-MM-DD (pass with from)',
        },
        'type': {
          'type': 'string',
          'enum': ['expense', 'income'],
          'description': 'Filter by type',
        },
        'category': {
          'type': 'string',
          'description': 'Filter by category',
        },
      },
    },
  },
};

const Map<String, Object?> _financeSummaryTool = {
  'type': 'function',
  'function': {
    'name': 'finance_summary',
    'description': 'Income, expenses, net and per-category expense '
        'totals over a date range, per currency, with optional '
        'type/category filters and a per-day/week/month breakdown '
        'via group_by. Always use this for money arithmetic — '
        'never compute totals yourself.',
    'parameters': {
      'type': 'object',
      'properties': {
        'from': {
          'type': 'string',
          'description': 'First day, YYYY-MM-DD',
        },
        'to': {'type': 'string', 'description': 'Last day, YYYY-MM-DD'},
        'group_by': {
          'type': 'string',
          'enum': ['category', 'day', 'week', 'month'],
          'description':
              'Adds a per-period breakdown (default: category only)',
        },
        'type': {
          'type': 'string',
          'enum': ['expense', 'income'],
          'description': 'Filter by type',
        },
        'category': {
          'type': 'string',
          'description': 'Filter by category',
        },
      },
      'required': ['from', 'to'],
    },
  },
};

const Map<String, Object?> _deleteFinanceEntryTool = {
  'type': 'function',
  'function': {
    'name': 'delete_finance_entry',
    'description': 'Delete a finance entry, by id.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
      },
      'required': ['id'],
    },
  },
};

const Map<String, Object?> _updateFinanceEntryTool = {
  'type': 'function',
  'function': {
    'name': 'update_finance_entry',
    'description': 'Correct a finance entry by id — fix the amount, '
        'type, category, date, currency or note (e.g. the user '
        'logged the wrong amount). Omitted fields stay unchanged; '
        'pass an empty string for note to clear it. Prefer this '
        'over delete + re-add.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
        'type': {'type': 'string', 'enum': ['expense', 'income']},
        'amount': {
          'type': 'number',
          'description': 'New amount (positive)',
        },
        'category': {'type': 'string', 'description': 'New category'},
        'date': {
          'type': 'string',
          'description': 'New date, YYYY-MM-DD',
        },
        'currency': {
          'type': 'string',
          'description': 'New currency code (default INR)',
        },
        'note': {
          'type': 'string',
          'description': 'New note (empty string clears it)',
        },
      },
      'required': ['id'],
    },
  },
};

const List<Map<String, Object?>> financeToolSchemas = [
  _addFinanceEntryTool,
  _listFinanceEntriesTool,
  _financeSummaryTool,
  _updateFinanceEntryTool,
  _deleteFinanceEntryTool,
];
