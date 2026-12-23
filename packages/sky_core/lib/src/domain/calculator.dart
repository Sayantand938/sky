import 'dart:math' as math;

/// A tiny, safe arithmetic evaluator backing the `calculate` tool.
///
/// Pure Dart — no eval, no I/O (domain layer, AGENTS.md rule 1).
/// Supports numbers (with decimals), `+ - * / % ^`, parentheses,
/// unary minus, and the functions `sqrt`, `abs`, `round`, `floor`,
/// `ceil`, `min`, `max`. Anything else throws a [FormatException]
/// with a readable message, which the backend returns to the model
/// as an error string so it can recover.
class Calculator {
  /// Evaluates [expression]; throws [FormatException] when malformed.
  static num evaluate(String expression) {
    final parser = _Parser(expression);
    final value = parser.parseAdditive();
    parser.skipWhitespace();
    if (!parser.atEnd) {
      throw FormatException('unexpected character "${parser.peek}"');
    }
    return value;
  }

  /// Formats a result for the tool reply: ints plain, doubles with
  /// up to 6 decimals (trailing zeros trimmed) — 0.1 + 0.2 -> "0.3".
  static String format(num value) {
    if (value is int) return '$value';
    final d = value.toDouble();
    if (!d.isFinite) return '$d';
    if (d == d.roundToDouble() && d.abs() < 1e15) {
      return '${d.toInt()}';
    }
    if (d.abs() >= 1e21) return d.toString();
    var text = d.toStringAsFixed(6);
    if (text.contains('.')) {
      text = text.replaceFirst(RegExp(r'0+$'), '');
      text = text.replaceFirst(RegExp(r'\.$'), '');
    }
    return text;
  }
}

class _Parser {
  _Parser(this.input);

  final String input;
  int pos = 0;

  bool get atEnd => pos >= input.length;

  String get peek => atEnd ? '' : input[pos];

  void skipWhitespace() {
    while (!atEnd && input[pos].trim().isEmpty) {
      pos++;
    }
  }

  bool consume(String char) {
    skipWhitespace();
    if (peek == char) {
      pos++;
      return true;
    }
    return false;
  }

  void expect(String char) {
    if (!consume(char)) {
      throw FormatException('expected "$char" at position $pos');
    }
  }

  num parseAdditive() {
    var value = parseMultiplicative();
    while (true) {
      if (consume('+')) {
        value = value + parseMultiplicative();
      } else if (consume('-')) {
        value = value - parseMultiplicative();
      } else {
        return value;
      }
    }
  }

  num parseMultiplicative() {
    var value = parsePower();
    while (true) {
      if (consume('*')) {
        value = value * parsePower();
      } else if (consume('/')) {
        final divisor = parsePower();
        if (divisor == 0) {
          throw const FormatException('division by zero');
        }
        value = value / divisor;
      } else if (consume('%')) {
        final divisor = parsePower();
        if (divisor == 0) {
          throw const FormatException('division by zero');
        }
        value = value % divisor;
      } else {
        return value;
      }
    }
  }

  num parsePower() {
    final base = parseUnary();
    if (consume('^')) {
      return _pow(base, parsePower()); // right associative
    }
    return base;
  }

  num parseUnary() {
    if (consume('-')) return -parseUnary();
    if (consume('+')) return parseUnary();
    return parsePrimary();
  }

  num parsePrimary() {
    skipWhitespace();
    if (consume('(')) {
      final value = parseAdditive();
      expect(')');
      return value;
    }
    final number = _tryNumber();
    if (number != null) return number;
    final identifier = _tryIdentifier();
    if (identifier != null) return _callFunction(identifier);
    throw FormatException('expected a number at position $pos');
  }

  num? _tryNumber() {
    skipWhitespace();
    final start = pos;
    var seenDigit = false;
    while (!atEnd && _isDigit(input[pos])) {
      pos++;
      seenDigit = true;
    }
    if (!atEnd && input[pos] == '.') {
      pos++;
      while (!atEnd && _isDigit(input[pos])) {
        pos++;
        seenDigit = true;
      }
    }
    if (!seenDigit) {
      pos = start;
      return null;
    }
    return num.tryParse(input.substring(start, pos));
  }

  String? _tryIdentifier() {
    skipWhitespace();
    final start = pos;
    while (!atEnd && _isAlpha(input[pos])) {
      pos++;
    }
    if (pos == start) return null;
    return input.substring(start, pos);
  }

  num _callFunction(String name) {
    expect('(');
    final args = <num>[];
    if (!consume(')')) {
      while (true) {
        args.add(parseAdditive());
        if (consume(')')) break;
        expect(',');
      }
    }
    switch (name) {
      case 'sqrt':
        _expectArgCount(name, args, 1);
        if (args[0] < 0) {
          throw const FormatException('sqrt of a negative number');
        }
        return _pow(args[0], 0.5);
      case 'abs':
        _expectArgCount(name, args, 1);
        return args[0].abs();
      case 'round':
        _expectArgCount(name, args, 1);
        return args[0].round();
      case 'floor':
        _expectArgCount(name, args, 1);
        return args[0].floor();
      case 'ceil':
        _expectArgCount(name, args, 1);
        return args[0].ceil();
      case 'min':
        if (args.isEmpty) {
          throw FormatException('min needs at least one argument');
        }
        return args.reduce((a, b) => a < b ? a : b);
      case 'max':
        if (args.isEmpty) {
          throw FormatException('max needs at least one argument');
        }
        return args.reduce((a, b) => a > b ? a : b);
      default:
        throw FormatException('unknown function "$name"');
    }
  }

  static void _expectArgCount(String name, List<num> args, int count) {
    if (args.length != count) {
      throw FormatException('$name takes exactly $count argument(s)');
    }
  }

  static num _pow(num base, num exponent) {
    if (base is int && exponent is int && exponent >= 0) {
      var result = 1;
      for (var i = 0; i < exponent; i++) {
        result *= base;
      }
      return result;
    }
    return math.pow(base.toDouble(), exponent.toDouble());
  }

  static bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  static bool _isAlpha(String char) {
    final code = char.codeUnitAt(0);
    return (code >= 0x61 && code <= 0x7a) ||
        (code >= 0x41 && code <= 0x5a);
  }
}
