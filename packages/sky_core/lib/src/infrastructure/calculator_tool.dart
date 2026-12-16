import 'dart:convert';

import '../domain/config.dart';
import '../domain/assistant_tool.dart';

/// Safe, deterministic arithmetic evaluator for totals, percentages and rounding.
class CalculatorTool implements AssistantTool {
  const CalculatorTool();

  @override
  String get name => 'calculator';

  @override
  String get description =>
      'Evaluate a safe arithmetic expression for derived totals, percentages, '
      'and rounding when no other tool already computed the value. Supports '
      '+, -, *, /, parentheses, decimals, unary signs, abs(x), min(a, b, ...), '
      'max(a, b, ...), and round(value, digits).';

  @override
  Map<String, Object?> get parameters => {
        'type': 'object',
        'properties': {
          'expression': {
            'type': 'string',
            'description':
                'Arithmetic expression, for example "1875 / 4785 * 100" or '
                    '"round(1875 / 4785 * 100, 2)".',
          },
          'precision': {
            'type': 'integer',
            'description':
                'Optional decimal places (0-${AppConfig.calculatorMaxPrecision}) '
                    'for the rounded result.',
          },
        },
        'required': ['expression'],
        'additionalProperties': false,
      };

  @override
  Future<String> call(Map<String, Object?> arguments) async {
    final raw = arguments['expression'];
    if (raw is! String || raw.trim().isEmpty) {
      return jsonEncode({'error': 'Provide a non-empty expression.'});
    }
    final expression = raw.trim();
    if (expression.length > AppConfig.calculatorMaxExpressionLength) {
      return jsonEncode({
        'error': 'Expression is too long '
            '(max ${AppConfig.calculatorMaxExpressionLength} characters).',
      });
    }
    int? precision;
    final rawPrecision = arguments['precision'];
    if (rawPrecision != null) {
      if (rawPrecision is int) {
        precision = rawPrecision;
      } else if (rawPrecision is num &&
          rawPrecision == rawPrecision.roundToDouble()) {
        precision = rawPrecision.toInt();
      } else if (rawPrecision is String) {
        precision = int.tryParse(rawPrecision.trim());
      }
      if (precision == null ||
          precision < 0 ||
          precision > AppConfig.calculatorMaxPrecision) {
        return jsonEncode({
          'error': 'precision must be an integer from 0 to '
              '${AppConfig.calculatorMaxPrecision}.',
        });
      }
    }
    try {
      final value = _ExpressionParser(expression).parse();
      final result = <String, Object?>{
        'expression': expression,
        'value': value,
      };
      if (precision != null) {
        final rounded = _round(value, precision);
        result['rounded'] = rounded;
        result['formatted'] = rounded.toStringAsFixed(precision);
      }
      return jsonEncode(result);
    } on _CalculationError catch (error) {
      return jsonEncode({'error': error.message});
    } on Object catch (error) {
      return jsonEncode({'error': 'Could not evaluate expression: $error'});
    }
  }
}

num _round(num value, int digits) {
  if (digits == 0 && value is int) return value;
  final rounded = double.parse(value.toStringAsFixed(digits));
  if (rounded == 0) {
    return digits == 0 ? 0 : 0.0;
  }
  if (digits == 0 &&
      rounded == rounded.truncateToDouble() &&
      rounded.abs() <= 9007199254740991) {
    return rounded.toInt();
  }
  return rounded;
}

class _CalculationError implements Exception {
  const _CalculationError(this.message);

  final String message;
}

num _checkedInt(BigInt value) {
  if (value.isValidInt) return value.toInt();
  throw const _CalculationError('Expression result is too large.');
}

num _add(num a, num b) {
  if (a is int && b is int) {
    return _checkedInt(BigInt.from(a) + BigInt.from(b));
  }
  return a + b;
}

num _subtract(num a, num b) {
  if (a is int && b is int) {
    return _checkedInt(BigInt.from(a) - BigInt.from(b));
  }
  return a - b;
}

num _multiply(num a, num b) {
  if (a is int && b is int) {
    return _checkedInt(BigInt.from(a) * BigInt.from(b));
  }
  return a * b;
}

num _negate(num value) {
  if (value is int) {
    return _checkedInt(-BigInt.from(value));
  }
  return -value;
}

num _absolute(num value) {
  if (value is int) {
    return _checkedInt(BigInt.from(value).abs());
  }
  return value.abs();
}

class _ExpressionParser {
  _ExpressionParser(this.source);

  final String source;
  int _pos = 0;
  int _depth = 0;

  num parse() {
    final value = _parseExpression();
    _skipWhitespace();
    if (_pos != source.length) {
      throw const _CalculationError('Unexpected token in expression.');
    }
    if (!value.isFinite) {
      throw const _CalculationError('Expression result is not finite.');
    }
    return value;
  }

  num _parseExpression() {
    var value = _parseTerm();
    while (true) {
      _skipWhitespace();
      if (_match('+')) {
        value = _add(value, _parseTerm());
      } else if (_match('-')) {
        value = _subtract(value, _parseTerm());
      } else {
        return value;
      }
    }
  }

  num _parseTerm() {
    var value = _parseUnary();
    while (true) {
      _skipWhitespace();
      if (_match('*')) {
        value = _multiply(value, _parseUnary());
      } else if (_match('/')) {
        final divisor = _parseUnary();
        if (divisor == 0) {
          throw const _CalculationError('Division by zero.');
        }
        value /= divisor;
      } else {
        return value;
      }
    }
  }

  num _parseUnary() {
    _skipWhitespace();
    if (_match('-')) return _negate(_parseUnary());
    if (_match('+')) return _parseUnary();
    return _parsePrimary();
  }

  num _parsePrimary() {
    _skipWhitespace();
    if (_pos >= source.length) {
      throw const _CalculationError('Unexpected end of expression.');
    }
    if (_match('(')) {
      _depth++;
      if (_depth > 32) {
        throw const _CalculationError('Expression is nested too deeply.');
      }
      final value = _parseExpression();
      _skipWhitespace();
      if (!_match(')')) {
        throw const _CalculationError('Missing closing parenthesis.');
      }
      _depth--;
      return value;
    }
    final char = source.substring(_pos, _pos + 1);
    if (_isDigit(char) || char == '.') {
      return _parseNumber();
    }
    if (_isLetter(char)) {
      return _parseFunction();
    }
    throw _CalculationError('Unexpected character "$char".');
  }

  num _parseNumber() {
    final start = _pos;
    var hasDot = false;
    var hasDigit = false;
    while (_pos < source.length) {
      final char = source.substring(_pos, _pos + 1);
      if (_isDigit(char)) {
        hasDigit = true;
        _pos++;
      } else if (char == '.' && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }
    if (!hasDigit) {
      throw const _CalculationError('Invalid number.');
    }
    if (_pos < source.length) {
      final exp = source.substring(_pos, _pos + 1);
      if (exp == 'e' || exp == 'E') {
        final save = _pos;
        _pos++;
        if (_pos < source.length) {
          final sign = source.substring(_pos, _pos + 1);
          if (sign == '+' || sign == '-') _pos++;
        }
        var digits = 0;
        while (_pos < source.length &&
            _isDigit(source.substring(_pos, _pos + 1))) {
          _pos++;
          digits++;
        }
        if (digits == 0) _pos = save;
      }
    }
    final raw = source.substring(start, _pos);
    final value = num.tryParse(raw);
    if (value == null) {
      throw _CalculationError('Invalid number "$raw".');
    }
    return value;
  }

  num _parseFunction() {
    final start = _pos;
    while (_pos < source.length &&
        _isLetter(source.substring(_pos, _pos + 1))) {
      _pos++;
    }
    final name = source.substring(start, _pos).toLowerCase();
    _skipWhitespace();
    if (!_match('(')) {
      throw _CalculationError('Expected "(" after function "$name".');
    }
    _depth++;
    if (_depth > 32) {
      throw const _CalculationError('Expression is nested too deeply.');
    }
    final args = <num>[];
    _skipWhitespace();
    if (!_match(')')) {
      while (true) {
        args.add(_parseExpression());
        _skipWhitespace();
        if (_match(')')) break;
        if (!_match(',')) {
          throw _CalculationError(
            'Expected "," or ")" in function "$name".',
          );
        }
      }
    }
    _depth--;
    switch (name) {
      case 'round':
        if (args.isEmpty || args.length > 2) {
          throw const _CalculationError(
            'round expects one or two arguments.',
          );
        }
        final digits = args.length == 2
            ? _integerArgument(args[1], 'round digits')
            : 0;
        if (digits < 0 || digits > AppConfig.calculatorMaxPrecision) {
          throw _CalculationError(
            'round digits must be between 0 and '
            '${AppConfig.calculatorMaxPrecision}.',
          );
        }
        return _round(args[0], digits);
      case 'abs':
        if (args.length != 1) {
          throw const _CalculationError('abs expects one argument.');
        }
        return _absolute(args[0]);
      case 'min':
        if (args.length < 2) {
          throw const _CalculationError('min expects at least two arguments.');
        }
        return args.reduce((a, b) => a < b ? a : b);
      case 'max':
        if (args.length < 2) {
          throw const _CalculationError('max expects at least two arguments.');
        }
        return args.reduce((a, b) => a > b ? a : b);
      default:
        throw _CalculationError('Unknown function "$name".');
    }
  }

  int _integerArgument(num value, String label) {
    if (!value.isFinite || value != value.roundToDouble()) {
      throw _CalculationError('$label must be an integer.');
    }
    return value.toInt();
  }

  bool _match(String token) {
    if (source.startsWith(token, _pos)) {
      _pos += token.length;
      return true;
    }
    return false;
  }

  void _skipWhitespace() {
    while (_pos < source.length) {
      final char = source.substring(_pos, _pos + 1);
      if (char == ' ' || char == '\n' || char == '\r' || char == '\t') {
        _pos++;
      } else {
        break;
      }
    }
  }

  bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  bool _isLetter(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        code == 95;
  }
}
