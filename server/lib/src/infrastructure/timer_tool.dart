part of 'session_tools.dart';

class TimerTool implements OperationTool {
  TimerTool(this._library);

  final SessionTools _library;

  static const List<String> _ops = ['start', 'stop', 'update', 'list', 'delete'];

  @override
  String get name => 'timer';

  @override
  String get description =>
      'Timed sessions. Ops: start (optional description/category/tags/'
      'startedAt), stop (optional id, defaults to active), update (id '
      'required), list (filters activeOnly/from/to/category/tag/limit), '
      'delete (id required). One active session at a time.';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'op': {
            'type': 'string',
            'enum': _ops,
            'description': 'Operation to perform.',
          },
          'id': {
            'type': 'string',
            'description': 'Session id for stop/update/delete.',
          },
          'description': {
            'type': ['string', 'null'],
            'description': 'Optional description; null/blank clears on update.',
          },
          'category': {
            'type': 'string',
            'description': 'Optional category (default general).',
          },
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'Optional tags.',
          },
          'startedAt': {
            'type': 'string',
            'description': 'Optional ISO-8601 start time.',
          },
          'stoppedAt': {
            'type': ['string', 'null'],
            'description': 'ISO-8601 stop time, or null to reopen.',
          },
          'from': {
            'type': 'string',
            'description': 'Inclusive ISO-8601 lower bound on startedAt.',
          },
          'to': {
            'type': 'string',
            'description': 'Exclusive ISO-8601 upper bound on startedAt.',
          },
          'tag': {
            'type': 'string',
            'description': 'Filter by exact tag.',
          },
          'activeOnly': {
            'type': 'boolean',
            'description': 'Only list active sessions.',
          },
          'limit': {
            'type': 'integer',
            'description': 'Max sessions (default 50, max 100).',
          },
        },
        'required': ['op'],
        'additionalProperties': false,
      };

  @override
  ToolEffect effectOf(Map<String, Object?> arguments) {
    switch (arguments['op']) {
      case 'start':
      case 'stop':
      case 'update':
        return ToolEffect.write;
      case 'delete':
        return ToolEffect.destructive;
      default:
        return ToolEffect.read;
    }
  }

  @override
  Future<String> call(Map<String, Object?> arguments) async {
    final rawOp = arguments['op'];
    final op = rawOp is String ? rawOp.trim() : '';
    switch (op) {
      case 'start':
        return _library._start(arguments);
      case 'stop':
        return _library._stop(arguments);
      case 'update':
        return _library._update(arguments);
      case 'list':
        return _library._list(arguments);
      case 'delete':
        return _library._delete(arguments);
      default:
        return jsonEncode({
          'error': 'Unknown op $op; valid ops: ${_ops.join(', ')}',
        });
    }
  }
}
