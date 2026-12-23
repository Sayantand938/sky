import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  num eval(String expression) => Calculator.evaluate(expression);

  test('basic arithmetic and precedence', () {
    expect(eval('2 + 3 * 4'), 14);
    expect(eval('(2 + 3) * 4'), 20);
    expect(eval('10 - 4 - 3'), 3);
    expect(eval('2 ^ 10'), 1024);
    expect(eval('2 ^ 3 ^ 2'), 512); // right associative
    expect(eval('7 % 3'), 1);
    expect(eval('7 / 2'), 3.5);
    expect(eval('-3 + 5'), 2);
    expect(eval('2 * -3'), -6);
    expect(eval(' 12 + 30 '), 42);
  });

  test('decimals and functions', () {
    expect(eval('0.1 + 0.2'), closeTo(0.3, 1e-9));
    expect(eval('.5 * 4'), 2);
    expect(eval('sqrt(16)'), 4);
    expect(eval('sqrt(2)'), closeTo(1.4142135, 1e-6));
    expect(eval('abs(-5)'), 5);
    expect(eval('round(2.5)'), 3);
    expect(eval('floor(2.9)'), 2);
    expect(eval('ceil(2.1)'), 3);
    expect(eval('min(3, 1, 2)'), 1);
    expect(eval('max(3, 1, 2)'), 3);
  });

  test('errors are FormatExceptions with readable messages', () {
    expect(() => eval('1 / 0'), throwsFormatException);
    expect(() => eval('1 % 0'), throwsFormatException);
    expect(() => eval('2 +'), throwsFormatException);
    expect(() => eval('foo(1)'), throwsFormatException);
    expect(() => eval('2 2'), throwsFormatException);
    expect(() => eval('sqrt(-1)'), throwsFormatException);
    expect(() => eval(''), throwsFormatException);
    expect(() => eval('(1 + 2'), throwsFormatException);
  });

  test('format renders clean results', () {
    expect(Calculator.format(4), '4');
    expect(Calculator.format(2215.0), '2215');
    expect(Calculator.format(2.5), '2.5');
    expect(Calculator.format(0.1 + 0.2), '0.3');
    expect(Calculator.format(1 / 3), '0.333333');
    expect(Calculator.format(-0.5), '-0.5');
  });
}
