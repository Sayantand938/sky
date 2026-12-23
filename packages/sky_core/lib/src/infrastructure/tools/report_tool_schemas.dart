// Report tool schema — write_report_file.
// Execution lives in report_tools.dart (which exports this file so// importers see both).

const Map<String, Object?> reportToolSchema = {
  'type': 'function',
  'function': {
    'name': 'write_report_file',
    'description': 'Write a self-contained one-page HTML report '
        '(inline CSS, no external resources, no scripts — active '
        'content is stripped) into the reports folder, so the user '
        'can open it in their browser. Style: minimalist, JetBrains '
        'Mono font, proper inline-SVG charts. After calling this, '
        'include a line containing only [[report:filename.html]] '
        '(the exact filename you wrote) in your reply — the app '
        'renders it as a file card with an Open button. Offer this '
        'when the user asks for a report.',
    'parameters': {
      'type': 'object',
      'properties': {
        'filename': {
          'type': 'string',
          'description': 'Report file name, e.g. '
              '"december-money.html" (slugified, .html enforced)',
        },
        'html': {
          'type': 'string',
          'description': 'The complete self-contained HTML document '
              'with inline CSS',
        },
      },
      'required': ['filename', 'html'],
    },
  },
};
