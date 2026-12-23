import 'package:test/test.dart';

import 'package:sky_core/sky_core.dart';

void main() {
  const block =
      '<<<<<<< SEARCH\n- Role: designer\n=======\n- Role: engineer\n>>>>>>> REPLACE';

  test('applies a single block mid-content', () {
    final patch = MemoryPatch.parse(block);
    expect(patch.blocks.length, 1);
    expect(
      patch.applyTo('# Priya\n- Role: designer\n- Likes hiking'),
      '# Priya\n- Role: engineer\n- Likes hiking',
    );
  });

  test('multiple blocks apply in order', () {
    final patch = MemoryPatch.parse(
      '<<<<<<< SEARCH\naa\n=======\nbb\n>>>>>>> REPLACE\n'
      '<<<<<<< SEARCH\nbb\n=======\ncc\n>>>>>>> REPLACE',
    );
    expect(patch.applyTo('xx aa yy'), 'xx cc yy');
  });

  test('empty replacement deletes the search text', () {
    final patch = MemoryPatch.parse(
      '<<<<<<< SEARCH\n- Old\n\n=======\n>>>>>>> REPLACE',
    );
    expect(patch.applyTo('# Me\n- Old\n- New'), '# Me\n- New');
  });

  test('text outside blocks is ignored', () {
    final patch = MemoryPatch.parse(
      'Sure! Here is the patch:\n$block\nDone.',
    );
    expect(patch.applyTo('- Role: designer'), '- Role: engineer');
  });

  test('no blocks throws FormatException', () {
    expect(
      () => MemoryPatch.parse('no markers here'),
      throwsA(isA<FormatException>()),
    );
  });

  test('missing divider or replace marker throws FormatException', () {
    expect(
      () => MemoryPatch.parse('<<<<<<< SEARCH\nfoo'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => MemoryPatch.parse('<<<<<<< SEARCH\nfoo\n=======\nbar'),
      throwsA(isA<FormatException>()),
    );
  });

  test('empty search text throws FormatException', () {
    final patch = MemoryPatch.parse(
      '<<<<<<< SEARCH\n=======\nbar\n>>>>>>> REPLACE',
    );
    expect(() => patch.applyTo('foo'), throwsA(isA<FormatException>()));
  });

  test('search text not found throws a recoverable error', () {
    final patch = MemoryPatch.parse(block);
    expect(
      () => patch.applyTo('# Priya\n- Role: artist'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('not found'),
        ),
      ),
    );
  });

  test('ambiguous search text (multiple matches) throws', () {
    final patch = MemoryPatch.parse(
      '<<<<<<< SEARCH\n- Likes hiking\n=======\n- Likes trek\n>>>>>>> REPLACE',
    );
    expect(
      () => patch.applyTo('- Likes hiking\n- Likes hiking'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('more than once'),
        ),
      ),
    );
  });
}
