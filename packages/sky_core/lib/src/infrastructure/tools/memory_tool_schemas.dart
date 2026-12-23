// Memory tool schemas — the permanent-memory markdown tools.
// Execution lives in memory_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _saveMemoryTool = {
  'type': 'function',
  'function': {
    'name': 'save_person_memory',
    'description': 'Save or update the markdown memory file of a '
        'person. Call this when the user shares lasting details '
        'about themselves ("me") or about someone they mention — '
        'facts, preferences, relationships, ongoing projects. The '
        'file persists across conversations and the index is '
        'updated automatically.',
    'parameters': {
      'type': 'object',
      'properties': {
        'person': {
          'type': 'string',
          'description': 'The person\'s name, or "me" for the user',
        },
        'markdown': {
          'type': 'string',
          'description': 'The complete markdown content of that '
              'person\'s memory file',
        },
        'summary': {
          'type': 'string',
          'description': 'One-line description of what this file '
              'holds — shown in index.md',
        },
      },
      'required': ['person', 'markdown'],
    },
  },
};

const Map<String, Object?> _readMemoryTool = {
  'type': 'function',
  'function': {
    'name': 'read_memory_file',
    'description': 'Read the full content of a memory file. Use '
        'when you need a person\'s details beyond the index.',
    'parameters': {
      'type': 'object',
      'properties': {
        'person': {
          'type': 'string',
          'description': 'Person name or file name, e.g. "me" or '
              '"priya"',
        },
      },
      'required': ['person'],
    },
  },
};

const Map<String, Object?> _deleteMemoryTool = {
  'type': 'function',
  'function': {
    'name': 'delete_memory_file',
    'description': 'Delete a person\'s memory file (the index entry '
        'is removed automatically). Use when the user asks to '
        'forget someone or something.',
    'parameters': {
      'type': 'object',
      'properties': {
        'person': {
          'type': 'string',
          'description': 'Person name or file name',
        },
      },
      'required': ['person'],
    },
  },
};

const Map<String, Object?> _patchMemoryTool = {
  'type': 'function',
  'function': {
    'name': 'patch_memory_file',
    'description': 'Surgically edit a memory file with '
        'SEARCH/REPLACE blocks — for small targeted edits instead '
        'of rewriting the whole file with save_person_memory. '
        'Each block is exactly:\n'
        '<<<<<<< SEARCH\n'
        '<exact existing text from the file>\n'
        '=======\n'
        '<new text>\n'
        '>>>>>>> REPLACE\n'
        'The SEARCH text must match exactly once in the file — '
        'include enough surrounding context to make it unique. '
        'Multiple blocks apply in order. An empty replacement '
        'deletes the SEARCH text.',
    'parameters': {
      'type': 'object',
      'properties': {
        'person': {
          'type': 'string',
          'description': 'Person name or file name, e.g. "me" or '
              '"priya"',
        },
        'patch': {
          'type': 'string',
          'description': 'One or more SEARCH/REPLACE blocks',
        },
      },
      'required': ['person', 'patch'],
    },
  },
};

const List<Map<String, Object?>> memoryToolSchemas = [
  _saveMemoryTool,
  _readMemoryTool,
  _deleteMemoryTool,
  _patchMemoryTool,
];
