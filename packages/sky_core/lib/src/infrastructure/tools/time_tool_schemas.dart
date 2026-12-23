// Time-tracking tool schemas.
// Execution lives in time_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _addTimeEntryTool = {
  'type': 'function',
  'function': {
    'name': 'add_time_entry',
    'description': 'Track time spent on an activity. Times are ISO '
        '8601 local date-times or the keyword "now". Omit start to '
        'start now; omit stop to leave a running timer. Also use '
        'for retroactive entries with explicit start and stop.',
    'parameters': {
      'type': 'object',
      'properties': {
        'start': {
          'type': 'string',
          'description': 'ISO date-time or "now" (default: now)',
        },
        'stop': {
          'type': 'string',
          'description':
              'ISO date-time or "now"; omit for a running timer',
        },
        'category': {
          'type': 'string',
          'description':
              'Activity category, e.g. "flutter", "errands"',
        },
        'tags': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Optional tags',
        },
        'note': {'type': 'string', 'description': 'Optional note'},
      },
      'required': ['category'],
    },
  },
};

const Map<String, Object?> _stopTimeEntryTool = {
  'type': 'function',
  'function': {
    'name': 'stop_time_entry',
    'description': 'Stop a running timer at the current time. Omit '
        'id to stop the latest running timer.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {
          'type': 'integer',
          'description': 'Entry id (default: latest running)',
        },
      },
    },
  },
};

const Map<String, Object?> _listTimeEntriesTool = {
  'type': 'function',
  'function': {
    'name': 'list_time_entries',
    'description': 'List time entries with durations. Pass date '
        'for a single day, or from+to for a range (YYYY-MM-DD); '
        'with neither, lists today. Optional category and tag '
        'filters. Capped at 50 entries.',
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
        'category': {
          'type': 'string',
          'description': 'Filter by category',
        },
        'tag': {'type': 'string', 'description': 'Filter by tag'},
      },
    },
  },
};

const Map<String, Object?> _timeSummaryTool = {
  'type': 'function',
  'function': {
    'name': 'time_summary',
    'description': 'Total tracked durations over a date range, '
        'grouped by category (default) or by day/week/month via '
        'group_by, with optional category and tag filters. Always '
        'use this for duration arithmetic — never compute '
        'durations yourself.',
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
          'description': 'Grouping (default: category)',
        },
        'category': {
          'type': 'string',
          'description': 'Filter by category',
        },
        'tag': {'type': 'string', 'description': 'Filter by tag'},
      },
      'required': ['from', 'to'],
    },
  },
};

const Map<String, Object?> _deleteTimeEntryTool = {
  'type': 'function',
  'function': {
    'name': 'delete_time_entry',
    'description': 'Delete a time entry, by id.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
      },
      'required': ['id'],
    },
  },
};

const Map<String, Object?> _updateTimeEntryTool = {
  'type': 'function',
  'function': {
    'name': 'update_time_entry',
    'description': 'Correct a time entry by id — fix the start or '
        'stop time, category, tags or note (e.g. the user logged '
        'the wrong activity or time). Times are ISO 8601 local or '
        'the keyword "now". Omitted fields stay unchanged; pass '
        'an empty string for note to clear it. Prefer this over '
        'delete + re-add.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
        'start': {
          'type': 'string',
          'description': 'New start (ISO 8601 local or "now")',
        },
        'stop': {
          'type': 'string',
          'description': 'New stop (ISO 8601 local or "now")',
        },
        'category': {'type': 'string', 'description': 'New category'},
        'tags': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'New tags (replaces the old set)',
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

const List<Map<String, Object?>> timeToolSchemas = [
  _addTimeEntryTool,
  _stopTimeEntryTool,
  _listTimeEntriesTool,
  _timeSummaryTool,
  _updateTimeEntryTool,
  _deleteTimeEntryTool,
];
