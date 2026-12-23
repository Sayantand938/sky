// Task tool schemas — the agentic to-do list.
// Execution lives in task_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _addTaskTool = {
  'type': 'function',
  'function': {
    'name': 'add_task',
    'description': 'Add a task to your to-do list. Use proactively '
        'when the user mentions something they need to do, or when '
        'you break a goal into steps. Pass due (YYYY-MM-DD) when '
        'the user mentions a deadline or a day, priority when the '
        'user signals urgency, and note for extra details.',
    'parameters': {
      'type': 'object',
      'properties': {
        'title': {
          'type': 'string',
          'description': 'Short one-line task title',
        },
        'due': {
          'type': 'string',
          'description': 'Optional due date, YYYY-MM-DD',
        },
        'priority': {
          'type': 'string',
          'enum': ['low', 'medium', 'high'],
          'description': 'Optional priority (default medium)',
        },
        'note': {
          'type': 'string',
          'description': 'Optional extra details',
        },
      },
      'required': ['title'],
    },
  },
};

const Map<String, Object?> _listTasksTool = {
  'type': 'function',
  'function': {
    'name': 'list_tasks',
    'description': 'List tasks with their ids, status, due dates, '
        'priorities and notes. Open tasks carry OVERDUE / DUE '
        'TODAY markers computed from the clock — mention them '
        'proactively. Filter by status (open/done/all) or an '
        'inclusive due-date range for "what is due this week" '
        'questions.',
    'parameters': {
      'type': 'object',
      'properties': {
        'status': {
          'type': 'string',
          'enum': ['open', 'done', 'all'],
          'description': 'Filter by status (default all)',
        },
        'due_from': {
          'type': 'string',
          'description': 'Inclusive due-date start, YYYY-MM-DD',
        },
        'due_to': {
          'type': 'string',
          'description': 'Inclusive due-date end, YYYY-MM-DD',
        },
      },
    },
  },
};

const Map<String, Object?> _completeTaskTool = {
  'type': 'function',
  'function': {
    'name': 'complete_task',
    'description': 'Mark a task as done, by id.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The task id'},
      },
      'required': ['id'],
    },
  },
};

const Map<String, Object?> _updateTaskTool = {
  'type': 'function',
  'function': {
    'name': 'update_task',
    'description': 'Update a task by id — retitle it, reschedule '
        'it (new due date), change priority, or edit the note. '
        'Omitted fields stay unchanged; pass an empty string for '
        'due or note to clear that field. Prefer this over '
        'delete + re-add when rescheduling.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The task id'},
        'title': {
          'type': 'string',
          'description': 'New one-line title',
        },
        'due': {
          'type': 'string',
          'description':
              'New due date, YYYY-MM-DD (empty string clears it)',
        },
        'priority': {
          'type': 'string',
          'enum': ['low', 'medium', 'high'],
          'description': 'New priority',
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

const Map<String, Object?> _deleteTaskTool = {
  'type': 'function',
  'function': {
    'name': 'delete_task',
    'description': 'Delete a task, by id.',
    'parameters': {
      'type': 'object',
      'properties': {
        'id': {'type': 'integer', 'description': 'The task id'},
      },
      'required': ['id'],
    },
  },
};

const List<Map<String, Object?>> taskToolSchemas = [
  _addTaskTool,
  _listTasksTool,
  _completeTaskTool,
  _updateTaskTool,
  _deleteTaskTool,
];
