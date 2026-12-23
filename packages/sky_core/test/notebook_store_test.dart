import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;
  late File file;
  late NotebookStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('notebook_store_test');
    file = File('${temp.path}/notebook.md');
    store = NotebookStore(file);
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('read on a missing notebook returns empty', () async {
    expect(await store.read(), '');
  });

  test('append creates the notebook and accumulates', () async {
    await store.append('first secret\n');
    await store.append('second thought\n');

    expect(await store.read(), 'first secret\nsecond thought\n');
  });

  test('overwrite replaces everything', () async {
    await store.append('old stuff\n');
    await store.overwrite('brand new\n');

    expect(await store.read(), 'brand new\n');
  });

  test('a fresh instance reads the persisted file', () async {
    await store.append('persisted\n');
    expect(await NotebookStore(file).read(), 'persisted\n');
  });
}
