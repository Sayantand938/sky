part of 'database_query_tool.dart';

enum _ScanState {
  normal,
  singleQuote,
  doubleQuote,
  backtick,
  bracket,
  lineComment,
  blockComment,
}

class _SqlCheck {
  const _SqlCheck.ok(this.sql) : error = null;
  const _SqlCheck.error(this.error) : sql = null;

  final String? sql;
  final String? error;
}

_SqlCheck _validateQuery(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return const _SqlCheck.error('Provide a non-empty SQL query.');
  }
  final scan = _scanSql(trimmed);
  if (scan.error != null) return _SqlCheck.error(scan.error!);

  final semicolons = scan.semicolons;
  String statement;
  if (semicolons.isEmpty) {
    statement = trimmed;
  } else if (semicolons.length > 1) {
    return const _SqlCheck.error(
      'Only a single read-only SELECT or WITH statement is allowed.',
    );
  } else {
    final index = semicolons.single;
    final trailing = trimmed.substring(index + 1);
    if (!_onlyWhitespaceAndComments(trailing)) {
      return const _SqlCheck.error(
        'Only a single read-only SELECT or WITH statement is allowed.',
      );
    }
    statement = trimmed.substring(0, index).trimRight();
    if (statement.isEmpty) {
      return const _SqlCheck.error('Provide a non-empty SQL query.');
    }
  }

  final keywordStart = _skipIgnorable(trimmed, 0);
  var keywordEnd = keywordStart;
  while (keywordEnd < trimmed.length) {
    final code = trimmed.codeUnitAt(keywordEnd);
    final isLetter = (code >= 0x41 && code <= 0x5A) ||
        (code >= 0x61 && code <= 0x7A) ||
        code == 0x5F;
    if (!isLetter) break;
    keywordEnd++;
  }
  final keyword = trimmed.substring(keywordStart, keywordEnd).toUpperCase();
  if (keyword != 'SELECT' && keyword != 'WITH') {
    return const _SqlCheck.error(
      'Only read-only SELECT or WITH queries are allowed.',
    );
  }
  return _SqlCheck.ok(statement);
}

class _ScanResult {
  const _ScanResult(this.semicolons, this.error);
  final List<int> semicolons;
  final String? error;
}

_ScanResult _scanSql(String sql) {
  final semicolons = <int>[];
  var state = _ScanState.normal;
  var i = 0;
  final length = sql.length;
  while (i < length) {
    final ch = sql[i];
    final next = i + 1 < length ? sql[i + 1] : '';
    switch (state) {
      case _ScanState.normal:
        if (ch == "'") {
          state = _ScanState.singleQuote;
          i++;
        } else if (ch == '"') {
          state = _ScanState.doubleQuote;
          i++;
        } else if (ch == '`') {
          state = _ScanState.backtick;
          i++;
        } else if (ch == '[') {
          state = _ScanState.bracket;
          i++;
        } else if (ch == '-' && next == '-') {
          state = _ScanState.lineComment;
          i += 2;
        } else if (ch == '/' && next == '*') {
          state = _ScanState.blockComment;
          i += 2;
        } else if (ch == ';') {
          semicolons.add(i);
          i++;
        } else {
          i++;
        }
      case _ScanState.singleQuote:
        if (ch == "'") {
          if (next == "'") {
            i += 2;
          } else {
            state = _ScanState.normal;
            i++;
          }
        } else {
          i++;
        }
      case _ScanState.doubleQuote:
        if (ch == '"') {
          if (next == '"') {
            i += 2;
          } else {
            state = _ScanState.normal;
            i++;
          }
        } else {
          i++;
        }
      case _ScanState.backtick:
        if (ch == '`') {
          if (next == '`') {
            i += 2;
          } else {
            state = _ScanState.normal;
            i++;
          }
        } else {
          i++;
        }
      case _ScanState.bracket:
        if (ch == ']') {
          state = _ScanState.normal;
        }
        i++;
      case _ScanState.lineComment:
        if (ch == '\n') {
          state = _ScanState.normal;
        }
        i++;
      case _ScanState.blockComment:
        if (ch == '*' && next == '/') {
          state = _ScanState.normal;
          i += 2;
        } else {
          i++;
        }
    }
  }
  if (state == _ScanState.singleQuote) {
    return _ScanResult(semicolons, 'Unterminated string literal.');
  }
  if (state == _ScanState.doubleQuote) {
    return _ScanResult(semicolons, 'Unterminated quoted identifier.');
  }
  if (state == _ScanState.backtick) {
    return _ScanResult(semicolons, 'Unterminated quoted identifier.');
  }
  if (state == _ScanState.bracket) {
    return _ScanResult(semicolons, 'Unterminated quoted identifier.');
  }
  if (state == _ScanState.blockComment) {
    return _ScanResult(semicolons, 'Unterminated block comment.');
  }
  return _ScanResult(semicolons, null);
}

bool _onlyWhitespaceAndComments(String input) {
  var i = 0;
  final length = input.length;
  while (i < length) {
    final code = input.codeUnitAt(i);
    if (code == 0x20 ||
        code == 0x09 ||
        code == 0x0A ||
        code == 0x0D ||
        code == 0x0B ||
        code == 0x0C) {
      i++;
      continue;
    }
    if (i + 1 < length && input[i] == '-' && input[i + 1] == '-') {
      final newline = input.indexOf('\n', i + 2);
      if (newline < 0) return true;
      i = newline + 1;
      continue;
    }
    if (i + 1 < length && input[i] == '/' && input[i + 1] == '*') {
      final end = input.indexOf('*/', i + 2);
      if (end < 0) return false;
      i = end + 2;
      continue;
    }
    return false;
  }
  return true;
}

int _skipIgnorable(String input, int start) {
  var i = start;
  final length = input.length;
  while (i < length) {
    final code = input.codeUnitAt(i);
    if (code == 0x20 ||
        code == 0x09 ||
        code == 0x0A ||
        code == 0x0D ||
        code == 0x0B ||
        code == 0x0C) {
      i++;
      continue;
    }
    if (i + 1 < length && input[i] == '-' && input[i + 1] == '-') {
      final newline = input.indexOf('\n', i + 2);
      if (newline < 0) return length;
      i = newline + 1;
      continue;
    }
    if (i + 1 < length && input[i] == '/' && input[i + 1] == '*') {
      final end = input.indexOf('*/', i + 2);
      if (end < 0) return length;
      i = end + 2;
      continue;
    }
    break;
  }
  return i;
}

class _QueryDataTool implements AssistantTool {
  _QueryDataTool(this._database);

  final DatabaseQueryTools _database;

  @override
  String get name => 'query_data';

  @override
  String get description =>
      'Run a single read-only SELECT or WITH query against the local SQLite '
      'database for analytics. Returns columns and rows as JSON. At most '
      '${_database.rowCap} rows are returned per call (truncated rows are '
      'flagged), and very long text cells are shortened. The schema is in '
      'the system prompt; call describe_schema only if you need columns or '
      'indexes not listed there.';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'sql': {
            'type': 'string',
            'description':
                'One read-only SELECT or WITH statement. A single trailing '
                    'semicolon is allowed.',
          },
        },
        'required': ['sql'],
        'additionalProperties': false,
      };

  @override
  Future<String> call(Map<String, Object?> arguments) =>
      _database._queryData(arguments);
}

class _DescribeSchemaTool implements AssistantTool {
  _DescribeSchemaTool(this._database);

  final DatabaseQueryTools _database;

  @override
  String get name => 'describe_schema';

  @override
  String get description =>
      'Describe the local SQLite database schema. Lists tables and views with '
      'their columns and lists indexes, as JSON. Use this only when the '
      'schema summary in the system prompt is insufficient, for example to '
      'find indexes or columns not listed there.';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': <String, Object?>{},
        'required': <String>[],
        'additionalProperties': false,
      };

  @override
  Future<String> call(Map<String, Object?> arguments) =>
      _database._describeSchema();
}
