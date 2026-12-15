import 'dart:convert';
import 'dart:io';

import 'package:sky_server/src/domain/assistant_tool.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:test/test.dart';

Map<String, Object?> _encode(Object? value) =>
    jsonDecode(jsonEncode(value)) as Map<String, Object?>;

void main() {
  late Directory root;
  late AssistantTool tool;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sky-docs-');
    tool = DocumentTools(root: root.path).tools.single;
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<Map<String, Object?>> call(
    String op, [
    Map<String, Object?> arguments = const {},
  ]) async =>
      _encode(jsonDecode(await tool.call({'op': op, ...arguments})));

  test('documents tool exposes list, search and read ops', () {
    expect(tool.name, 'documents');
    expect(tool.parameters['required'], ['op']);
    final props =
        (tool.parameters['properties'] as Map).cast<String, Object?>();
    expect((props['op'] as Map)['enum'], ['list', 'search', 'read']);
    expect((props['query'] as Map)['type'], 'string');
    expect((props['path'] as Map)['type'], 'string');
  });

  test('list returns allowed files sorted and skips hidden ones', () async {
    Directory('${root.path}/notes').createSync();
    File('${root.path}/notes/b.md').writeAsStringSync('# B');
    File('${root.path}/a.txt').writeAsStringSync('A');
    File('${root.path}/.secret.txt').writeAsStringSync('hidden');
    File('${root.path}/image.png').writeAsBytesSync([1, 2, 3]);

    final result = await call('list');
    expect(result['count'], 2);
    expect(
      (result['documents'] as List).map((e) => (e as Map)['path']),
      ['a.txt', 'notes/b.md'],
    );
  });

  test('read returns content and supports offset pagination', () async {
    File('${root.path}/notes.md').writeAsStringSync('abcdefghij');
    final full = await call('read', {'path': 'notes.md'});
    expect(full['content'], 'abcdefghij');
    expect(full['truncated'], false);

    final page = await call('read', {
      'path': 'notes.md',
      'offset': 4,
      'maxChars': 3,
    });
    expect(page['content'], 'efg');
    expect(page['truncated'], true);
    expect(page['nextOffset'], 7);
  });

  test('read rejects traversal, absolute and unsupported paths', () async {
    File('${root.path}/ok.txt').writeAsStringSync('ok');
    for (final path in ['../outside.txt', '/etc/passwd', 'a/../../b.txt']) {
      final result = await call('read', {'path': path});
      expect(result['error'], isNotNull, reason: path);
    }
    final unsupported = await call('read', {'path': 'image.png'});
    expect(unsupported['error'], isNotNull);
  });

  test('search finds case-insensitive matches with line numbers', () async {
    File('${root.path}/one.txt').writeAsStringSync('First line\nHello Sky\n');
    File('${root.path}/two.md').writeAsStringSync('say hello again');

    final result = await call('search', {'query': 'HELLO'});
    final matches = result['matches'] as List;
    expect(matches, hasLength(2));
    expect((matches[0] as Map)['path'], 'one.txt');
    expect((matches[0] as Map)['line'], 2);
    expect((matches[1] as Map)['path'], 'two.md');
  });

  test('tools handle a missing documents folder', () async {
    final missing = DocumentTools(root: '${root.path}/nope');
    final listTool = missing.tools.single;
    final result = _encode(jsonDecode(await listTool.call({'op': 'list'})));
    expect(result['documents'], isEmpty);
  });
}
