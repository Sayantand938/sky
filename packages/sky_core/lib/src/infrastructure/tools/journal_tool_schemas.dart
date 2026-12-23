// Journal tool schemas — the JSON journal.
// Execution lives in journal_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _addJournalEntryTool = {
  'type': 'function',
  'function': {
    'name': 'add_journal_entry',
    'description': 'Append an entry to the journal (stored as '
        'structured JSON in memory/journal/entries.json, with a '
        'day-wise markdown view per day). Use it to record what '
        'happened during the day and your own thoughts — author '
        '"sky" for your reflections, "me" when the user dictates '
        'a journal entry. Pass date (YYYY-MM-DD) to backfill a '
        'past day, or a FUTURE date to record a schedule. Add '
        'tags so specific events stay findable later (e.g. '
        '["marriage", "food"] for a wedding where the user ate '
        'biriyani) — the user will ask "when did I last..." '
        'questions that search_journal and jq answer via tags.',
    'parameters': {
      'type': 'object',
      'properties': {
        'text': {
          'type': 'string',
          'description': 'The entry text (markdown allowed)',
        },
        'author': {
          'type': 'string',
          'enum': ['sky', 'me'],
          'description': 'Who the entry is from',
        },
        'date': {
          'type': 'string',
          'description':
              'Optional day, YYYY-MM-DD (default: today; future '
              'dates are schedules)',
        },
        'tags': {
          'type': 'array',
          'items': {'type': 'string'},
          'description':
              'Optional searchable labels, e.g. ["marriage", '
              '"food", "schedule"]',
        },
      },
      'required': ['text', 'author'],
    },
  },
};

const Map<String, Object?> _readJournalTool = {
  'type': 'function',
  'function': {
    'name': 'read_journal',
    'description': 'Read the full journal of one day. Omit date '
        'for today.',
    'parameters': {
      'type': 'object',
      'properties': {
        'date': {
          'type': 'string',
          'description': 'Day, YYYY-MM-DD (default: today)',
        },
      },
    },
  },
};

const Map<String, Object?> _listJournalDaysTool = {
  'type': 'function',
  'function': {
    'name': 'list_journal_days',
    'description': 'List recent days that have journal entries, '
        'newest first, with a one-line preview of each and the '
        'authors of the entries (Me = the user, Sky = herself). '
        'Check the authors when asked who wrote something.',
    'parameters': {'type': 'object', 'properties': {}},
  },
};

const Map<String, Object?> _searchJournalTool = {
  'type': 'function',
  'function': {
    'name': 'search_journal',
    'description': 'Search journal entries — for "when did I '
        'last..." questions about past events and upcoming '
        'schedules. Filters combine: query (case-insensitive text '
        'match over the entry text and tags), tags (entry must '
        'carry ALL of them), author, and an inclusive date range. '
        'Returns matching entries newest first. For complex '
        'queries use jq_query on file "journal_entries" instead.',
    'parameters': {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Text to match in the entry text or tags',
        },
        'tags': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'Tags the entry must have all of',
        },
        'author': {
          'type': 'string',
          'enum': ['sky', 'me'],
          'description': 'Only entries by this author',
        },
        'from': {
          'type': 'string',
          'description': 'Inclusive start date, YYYY-MM-DD',
        },
        'to': {
          'type': 'string',
          'description': 'Inclusive end date, YYYY-MM-DD',
        },
      },
    },
  },
};

const Map<String, Object?> _updateJournalEntryTool = {
  'type': 'function',
  'function': {
    'name': 'update_journal_entry',
    'description': 'Edit a journal entry by id — fix the text, '
        'move it to another day, retag it, or change the author. '
        'Omitted fields stay unchanged. Prefer this over '
        'delete + re-add when correcting a mistake.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
        'text': {'type': 'string', 'description': 'New text'},
        'date': {
          'type': 'string',
          'description':
              'New day, YYYY-MM-DD (a future date reschedules it)',
        },
        'time': {'type': 'string', 'description': 'New time, HH:MM'},
        'author': {
          'type': 'string',
          'enum': ['sky', 'me'],
          'description': 'New author',
        },
        'tags': {
          'type': 'array',
          'items': {'type': 'string'},
          'description': 'New tags (replaces the old set)',
        },
      },
      'required': ['id'],
    },
  },
};

const Map<String, Object?> _deleteJournalEntryTool = {
  'type': 'function',
  'function': {
    'name': 'delete_journal_entry',
    'description': 'Delete a journal entry by id.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The entry id'},
      },
      'required': ['id'],
    },
  },
};

const List<Map<String, Object?>> journalToolSchemas = [
  _addJournalEntryTool,
  _readJournalTool,
  _listJournalDaysTool,
  _searchJournalTool,
  _updateJournalEntryTool,
  _deleteJournalEntryTool,
];
