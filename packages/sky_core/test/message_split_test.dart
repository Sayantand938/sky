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

  test('parseReportMarker reads exact-marker bubbles only', () {
    expect(parseReportMarker('[[report:dec.html]]'), 'dec.html');
    expect(parseReportMarker('  [[report:x.html]]  '), 'x.html');
    expect(parseReportMarker('report ready'), isNull);
    expect(parseReportMarker('see [[report:dec.html]]'), isNull);
  });

  test('splitReplyBubbles keeps marker bubbles separate', () {
    expect(splitReplyBubbles('report ready ||| [[report:dec.html]]'), [
      'report ready',
      '[[report:dec.html]]',
    ]);
    // Marker on its own line without the delimiter still splits out.
    expect(splitReplyBubbles('Done.\n\n[[report:dec.html]]'), [
      'Done.',
      '[[report:dec.html]]',
    ]);
    // Inline marker mentions stay part of the text bubble.
    expect(splitReplyBubbles('see [[report:dec.html]] for details'), [
      'see [[report:dec.html]] for details',
    ]);
    expect(splitReplyBubbles('plain reply'), ['plain reply']);
  });
}
