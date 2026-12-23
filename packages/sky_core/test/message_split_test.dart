import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  test('reply without delimiter is a single message', () {
    expect(splitReply('just one thought'), ['just one thought']);
    expect(splitReply('  padded  '), ['padded']);
  });

  test('delimiter splits into separate bubbles', () {
    expect(splitReply('one|||two'), ['one', 'two']);
    expect(splitReply('one\n|||\ntwo\n|||\nthree'), [
      'one',
      'two',
      'three',
    ]);
  });

  test('whitespace and empty parts are dropped', () {
    expect(splitReply('a|||   |||b'), ['a', 'b']);
    expect(splitReply('  first  |||  second  '), ['first', 'second']);
  });

  test('delimiter-only reply falls back to the whole text', () {
    expect(splitReply('|||'), ['|||']);
  });
}
