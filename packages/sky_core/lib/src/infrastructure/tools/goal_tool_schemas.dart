// Goal tool schemas — goals & budgets.
// Execution lives in goal_tools.dart (which exports this file so// importers see both).

/// Always available — exact arithmetic, never mental math.
const List<Map<String, Object?>> goalToolSchemas = [
  {
    'type': 'function',
    'function': {
      'name': 'add_goal',
      'description': 'Track a goal or budget: a spending limit '
          '("spend under 10000 INR on food this month") or a time '
          'target ("10 hours of flutter per week"). Offer this '
          'when the user mentions a budget, a spending limit, or '
          'a recurring target.',
      'parameters': {
        'type': 'object',
        'properties': {
          'title': {
            'type': 'string',
            'description': 'Short one-line goal title',
          },
          'kind': {
            'type': 'string',
            'enum': ['spending_limit', 'time_target'],
            'description': 'spending_limit = stay under a money '
                'amount; time_target = reach an hours amount',
          },
          'category': {
            'type': 'string',
            'description': 'The finance or time category this '
                'goal tracks (e.g. "food", "flutter")',
          },
          'period': {
            'type': 'string',
            'enum': ['week', 'month'],
            'description': 'Weekly or monthly goal',
          },
          'target': {
            'type': 'number',
            'description': 'The limit (INR) for spending_limit '
                'or the hours for time_target',
          },
        },
        'required': [
          'title',
          'kind',
          'category',
          'period',
          'target',
        ],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'list_goals',
      'description': 'List tracked goals with their ids, kind, '
          'category, period and target.',
      'parameters': {'type': 'object', 'properties': {}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'check_goals',
      'description': 'Compute current progress for each goal over '
          'the current week/month — spent vs limit or hours vs '
          'target, with an ON TRACK / WARNING / EXCEEDED / BEHIND / '
          'MET status computed from the clock. ALWAYS use this for '
          '"how am I doing on my goals" questions; never compute '
          'progress yourself.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'integer',
            'description': 'Optional: check only this goal id',
          },
        },
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'update_goal',
      'description': 'Edit a tracked goal by id — retitle it, '
          'change the kind, category, period or target (e.g. the '
          'user raises their budget). Omitted fields stay '
          'unchanged. Prefer this over delete + re-add.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer', 'description': 'The goal id'},
          'title': {
            'type': 'string',
            'description': 'New one-line title',
          },
          'kind': {
            'type': 'string',
            'enum': ['spending_limit', 'time_target'],
          },
          'category': {'type': 'string', 'description': 'New category'},
          'period': {
            'type': 'string',
            'enum': ['week', 'month'],
          },
          'target': {
            'type': 'number',
            'description': 'New target (positive)',
          },
        },
        'required': ['id'],
      },
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'delete_goal',
      'description': 'Delete a tracked goal by id.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer', 'description': 'The goal id'},
        },
        'required': ['id'],
      },
    },
  },
];
