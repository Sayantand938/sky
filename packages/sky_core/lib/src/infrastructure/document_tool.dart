part of 'document_tools.dart';

class DocumentsTool implements OperationTool {
  DocumentsTool(this._library);

  final DocumentTools _library;

  static const List<String> _ops = ['list', 'search', 'read'];

  @override
  String get name => 'documents';

  @override
  String get description =>
      'Stored documents. Ops: list (relative paths and sizes), search '
      '(query required; optional limit), read (path required; optional offset '
      'and maxChars). Supports text, Markdown, CSV, JSON, YAML and PDF.';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'op': {
            'type': 'string',
            'enum': _ops,
            'description': 'Operation to perform.',
          },
          'path': {
            'type': 'string',
            'description': 'Relative document path for read.',
          },
          'query': {
            'type': 'string',
            'description': 'Case-insensitive text phrase for search.',
          },
          'offset': {
            'type': 'integer',
            'description': 'Character offset for read (default 0).',
          },
          'maxChars': {
            'type': 'integer',
            'description': 'Max characters for read.',
          },
          'limit': {
            'type': 'integer',
            'description': 'Max matches for search (default 20, max 50).',
          },
        },
        'required': ['op'],
        'additionalProperties': false,
      };

  @override
  ToolEffect effectOf(Map<String, Object?> arguments) => ToolEffect.read;

  @override
  Future<String> call(Map<String, Object?> arguments) async {
    final rawOp = arguments['op'];
    final op = rawOp is String ? rawOp.trim() : '';
    switch (op) {
      case 'list':
        return _library._list();
      case 'search':
        return _library._search(arguments);
      case 'read':
        return _library._read(arguments);
      default:
        return jsonEncode({
          'error': 'Unknown op $op; valid ops: ${_ops.join(', ')}',
        });
    }
  }
}
