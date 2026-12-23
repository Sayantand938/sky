// General tool schemas — calculate and jq_query.
// Execution lives in general_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> calculateToolSchema = {
  'type': 'function',
  'function': {
    'name': 'calculate',
    'description': 'Evaluate an arithmetic expression exactly. Use '
        'for ANY math instead of computing in your head. Supports '
        '+ - * / % ^, parentheses, decimals, and the functions '
        'sqrt, abs, round, floor, ceil, min, max. Example: '
        '"(5000 - 570) / 3"',
    'parameters': {
      'type': 'object',
      'properties': {
        'expression': {
          'type': 'string',
          'description': 'The arithmetic expression to evaluate',
        },
      },
      'required': ['expression'],
    },
  },
};

/// Sandboxed, read-only ad-hoc queries over the tracking files.
const Map<String, Object?> jqQueryToolSchema = {
  'type': 'function',
  'function': {
    'name': 'jq_query',
    'description': 'Run a read-only jq filter over a tracking data '
        'file, for ad-hoc questions the typed tools cannot '
        'answer. jq cannot modify data — it only reads and '
        'prints. Pick the file by name (never a path) and pass '
        'the jq filter as a string. Example: file '
        '"finance_entries", filter ".entries[] | '
        'select(.amount > 500)"',
    'parameters': {
      'type': 'object',
      'properties': {
        'file': {
          'type': 'string',
          'enum': [
            'time_entries',
            'finance_entries',
            'journal_entries',
            'tasks',
            'goals',
          ],
          'description': 'Which data file to query',
        },
        'filter': {
          'type': 'string',
          'description': 'The jq filter to run',
        },
      },
      'required': ['file', 'filter'],
    },
  },
};
