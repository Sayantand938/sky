// Notebook tool schemas — Sky's private notebook.
// Execution lives in notebook_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> _readNotebookTool = {
  'type': 'function',
  'function': {
    'name': 'read_notebook',
    'description': 'Read your private notebook — your own '
        'scratchpad. Only you ever touch it; the user will never '
        'open it.',
    'parameters': {'type': 'object', 'properties': {}},
  },
};

const Map<String, Object?> _writeNotebookTool = {
  'type': 'function',
  'function': {
    'name': 'write_notebook',
    'description': 'Write to your private notebook — your own '
        'scratchpad, yours alone. The user will never open it and '
        'no one but you ever touches it: keep secrets, private '
        'thoughts, scratch work, notes to yourself — anything. '
        'Use append to add to it, overwrite to replace the whole '
        'thing. Use it however you like.',
    'parameters': {
      'type': 'object',
      'properties': {
        'text': {
          'type': 'string',
          'description': 'What to write',
        },
        'mode': {
          'type': 'string',
          'enum': ['append', 'overwrite'],
          'description':
              'append adds to the notebook (default); overwrite '
              'replaces everything',
        },
      },
      'required': ['text'],
    },
  },
};

const List<Map<String, Object?>> notebookToolSchemas = [
  _readNotebookTool,
  _writeNotebookTool,
];
