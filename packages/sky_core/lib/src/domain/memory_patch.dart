/// A surgical edit to a text file: one or more SEARCH/REPLACE blocks.
///
/// Format (Aider-style — chosen over git unified diff because LLMs
/// reliably copy exact text but reliably miscount the line numbers
/// that `@@ -l,s +l,s @@` hunk headers demand):
///
///     <<<<<<< SEARCH
///     exact existing text
///     =======
///     replacement text
///     >>>>>>> REPLACE
///
/// Rules:
/// - The SEARCH text must match exactly once in the content —
///   include enough surrounding context to make it unique.
/// - Blocks apply in order; each sees the previous one's result.
/// - An empty replacement deletes the SEARCH text.
/// - Text outside the blocks is ignored.
///
/// Pure Dart, no I/O — the stores decide which file to apply it to.
class MemoryPatch {
  MemoryPatch._(this.blocks);

  /// The parsed blocks, in order.
  final List<PatchBlock> blocks;

  static const String searchMarker = '<<<<<<< SEARCH';
  static const String divideMarker = '=======';
  static const String replaceMarker = '>>>>>>> REPLACE';

  /// Parses [patch] into blocks. Throws [FormatException] when the
  /// markers are malformed or no blocks are present.
  static MemoryPatch parse(String patch) {
    final lines = patch.split('\n');
    final blocks = <PatchBlock>[];
    var i = 0;
    while (i < lines.length) {
      if (lines[i].trim() != searchMarker) {
        i++;
        continue;
      }
      i++;
      final search = <String>[];
      while (i < lines.length && lines[i].trim() != divideMarker) {
        search.add(lines[i]);
        i++;
      }
      if (i == lines.length) {
        throw const FormatException(
          'SEARCH block has no ======= divider',
        );
      }
      i++;
      final replace = <String>[];
      while (i < lines.length && lines[i].trim() != replaceMarker) {
        replace.add(lines[i]);
        i++;
      }
      if (i == lines.length) {
        throw const FormatException(
          'block has no >>>>>>> REPLACE marker',
        );
      }
      i++;
      blocks.add(PatchBlock(search.join('\n'), replace.join('\n')));
    }
    if (blocks.isEmpty) {
      throw const FormatException('no SEARCH/REPLACE blocks found');
    }
    return MemoryPatch._(blocks);
  }

  /// Applies every block to [content], in order. Throws
  /// [FormatException] when a SEARCH text is empty, missing, or
  /// matches more than once — the caller returns the message to the
  /// model so it can retry with more context.
  String applyTo(String content) {
    var result = content;
    for (final block in blocks) {
      if (block.search.isEmpty) {
        throw const FormatException('SEARCH text is empty');
      }
      final first = result.indexOf(block.search);
      if (first == -1) {
        throw FormatException(
          'SEARCH text not found: ${_preview(block.search)}',
        );
      }
      if (result.indexOf(block.search, first + block.search.length) !=
          -1) {
        throw FormatException(
          'SEARCH text matches more than once — include more '
          'surrounding context: ${_preview(block.search)}',
        );
      }
      result = result.replaceRange(
        first,
        first + block.search.length,
        block.replace,
      );
    }
    return result;
  }

  static String _preview(String text) {
    const cap = 60;
    final oneLine = text.replaceAll('\n', r'\n');
    return oneLine.length > cap
        ? '${oneLine.substring(0, cap)}...'
        : oneLine;
  }
}

/// One SEARCH/REPLACE block.
class PatchBlock {
  const PatchBlock(this.search, this.replace);

  /// The exact existing text to find (must match exactly once).
  final String search;

  /// The replacement text — empty deletes the SEARCH text.
  final String replace;
}
