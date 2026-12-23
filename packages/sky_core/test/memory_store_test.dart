import 'dart:io';

import 'package:test/test.dart';

import 'package:sky_core/sky_core_infra.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('memory_store_test');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('save writes slugified files and loadAll reads them back', () async {
    final store = MemoryStore(temp);
    await store.save('Priya Sharma', '# Priya\n- Likes hiking');
    await store.save('me', '# Me\n- Name: Sayantan');

    final entries = await store.loadAll();
    // index.md is auto-created on the first save.
    expect(entries.map((e) => e.name), [
      'index.md',
      'me.md',
      'priya-sharma.md',
    ]);
    expect(entries[1].content, contains('Sayantan'));
    expect(entries[2].content, contains('hiking'));
  });

  test('loadAll on a missing directory returns empty', () async {
    final store = MemoryStore(Directory('${temp.path}/nope'));
    expect(await store.loadAll(), isEmpty);
  });

  test('save overwrites an existing person file', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- old');
    await store.save('Priya', '# Priya\n- new');

    expect(await store.read('priya'), contains('new'));
  });

  test('read returns content, accepts file names, null when missing', () async {
    final store = MemoryStore(temp);
    await store.save('me', '# Me\n- Name: Sayantan');

    expect(await store.read('me'), contains('Sayantan'));
    expect(await store.read('me.md'), contains('Sayantan'));
    expect(await store.read('priya'), isNull);
  });

  test('delete removes the file and reports missing files', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Likes hiking');

    expect(await store.delete('priya'), isTrue);
    expect(await store.read('priya'), isNull);
    expect(await store.delete('priya'), isFalse);
  });

  test('save rebuilds the index with the model summary', () async {
    final store = MemoryStore(temp);
    await store.save(
      'me',
      '# Me\n- Name: Sayantan',
      summary: 'Me: Sayantan, building Sky',
    );
    await store.save(
      'priya',
      '# Priya\n- Likes hiking',
      summary: 'Priya: friend, cat Miso, loves hiking',
    );

    final index = await store.read('index');
    expect(index, contains('`me.md` — Me: Sayantan, building Sky'));
    expect(
      index,
      contains('`priya.md` — Priya: friend, cat Miso, loves hiking'),
    );
  });

  test('index falls back to the first heading without a summary', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Likes hiking');

    expect(await store.read('index'), contains('`priya.md` — Priya'));
  });

  test('delete removes the index entry', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Likes hiking',
        summary: 'Priya: friend');
    await store.save('me', '# Me\n- Name: Sayantan', summary: 'Me');

    await store.delete('priya');

    final index = await store.read('index');
    expect(index, isNot(contains('priya.md')));
    expect(index, contains('me.md'));
  });

  test('summaries survive later rebuilds', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Likes hiking',
        summary: 'Priya: friend, cat Miso');
    await store.save('me', '# Me\n- Name: Sayantan'); // triggers rebuild

    expect(await store.read('index'), contains('Priya: friend, cat Miso'));
  });

  test('app-maintained files cannot be saved or deleted directly', () async {
    final store = MemoryStore(temp);
    await expectLater(store.save('index', 'x'), throwsArgumentError);
    await expectLater(store.delete('index.md'), throwsArgumentError);
    await expectLater(store.save('tasks', 'x'), throwsArgumentError);
    await expectLater(store.delete('tasks.md'), throwsArgumentError);
    await expectLater(store.save('journal', 'x'), throwsArgumentError);
    await expectLater(store.delete('journal.md'), throwsArgumentError);
    await expectLater(
      store.save('time_entries', 'x'),
      throwsArgumentError,
    );
    await expectLater(
      store.save('finance_entries', 'x'),
      throwsArgumentError,
    );
  });

  test('journal subdirectory files are not loaded as memory', () async {
    final journalDir = Directory('${temp.path}/journal');
    await journalDir.create();
    await File(
      '${journalDir.path}/2026-12-23.md',
    ).writeAsString('# Journal\n\nAn entry.');
    final store = MemoryStore(temp);

    expect(await store.loadAll(), isEmpty);

    await store.save('priya', '# Priya');
    final index = await store.read('index');
    expect(index, isNot(contains('2026-12-23')));
  });

  test('the private notebook is hidden and protected', () async {
    final store = MemoryStore(temp);
    await File('${temp.path}/notebook.md').writeAsString(
      '# My secret notebook\n\nhidden thoughts',
    );

    // Not injected into context...
    final entries = await store.loadAll();
    expect(entries.map((e) => e.name), isNot(contains('notebook.md')));

    // ...not listed in the index...
    await store.save('priya', '# Priya');
    final index = await store.read('index');
    expect(index, isNot(contains('notebook')));

    // ...and the memory tools cannot touch it.
    await expectLater(
      store.save('notebook', 'x'),
      throwsArgumentError,
    );
    await expectLater(
      store.delete('notebook.md'),
      throwsArgumentError,
    );
    await expectLater(
      store.patch('notebook', '<<<<<<< SEARCH\nx\n=======\ny\n>>>>>>> REPLACE'),
      throwsArgumentError,
    );

    // The file itself is untouched.
    expect(
      await File('${temp.path}/notebook.md').readAsString(),
      contains('hidden thoughts'),
    );
  });

  test('slugify neutralizes path traversal and odd characters', () {
    expect(MemoryStore.slugify('../../etc/passwd'), 'etc-passwd');
    expect(MemoryStore.slugify('  Priya  '), 'priya');
    expect(MemoryStore.slugify('***'), 'unknown');
    expect(MemoryStore.slugify('Me'), 'me');
    expect(MemoryStore.slugify('Anne-Marie'), 'anne-marie');
    expect(MemoryStore.slugify('priya.md'), 'priya');
  });

  test('save cannot escape the memory directory', () async {
    final store = MemoryStore(temp);
    final file = await store.save('../../evil', 'x');
    expect(file.path.startsWith(temp.path), isTrue);
    expect(file.uri.pathSegments.last, 'evil.md');
  });

  test('patch applies a surgical edit and leaves the rest untouched', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Role: designer\n- Likes hiking');

    await store.patch('priya', '<<<<<<< SEARCH\n- Role: designer\n=======\n- Role: engineer\n>>>>>>> REPLACE');

    expect(
      await store.read('priya'),
      '# Priya\n- Role: engineer\n- Likes hiking',
    );
  });

  test('patch supports multiple blocks and clean deletions', () async {
    final store = MemoryStore(temp);
    await store.save('me', '# Me\n- Name: Sayantan\n- Old fact\n- Likes coffee');

    await store.patch('me', '<<<<<<< SEARCH\n- Old fact\n\n=======\n>>>>>>> REPLACE\n'
        '<<<<<<< SEARCH\n- Likes coffee\n=======\n- Likes tea\n>>>>>>> REPLACE');

    expect(await store.read('me'), '# Me\n- Name: Sayantan\n- Likes tea');
  });

  test('patch rejects missing files, protected slugs and bad searches', () async {
    final store = MemoryStore(temp);
    await store.save('priya', '# Priya\n- Likes hiking');

    expect(
      () => store.patch('nobody', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => store.patch('index', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      () => store.patch('priya', '<<<<<<< SEARCH\n- Nope\n=======\n- Yep\n>>>>>>> REPLACE'),
      throwsA(isA<FormatException>()),
    );
    // Failed patches leave the file unchanged.
    expect(await store.read('priya'), '# Priya\n- Likes hiking');
  });

  test('agents.md is editable but cannot be deleted', () async {
    final store = MemoryStore(temp);
    await store.save('agents', '# How I work\n- Short replies');

    // She maintains her own manual through the memory tools…
    await store.patch('agents', '<<<<<<< SEARCH\n- Short replies\n=======\n- Short replies, casual tone\n>>>>>>> REPLACE');
    expect(await store.read('agents'), contains('casual tone'));
    await store.save('agents', '# How I work\n- rewritten wholesale');
    expect(await store.read('agents'), contains('rewritten'));
    // …and it loads into context and the index like other files.
    expect(
      (await store.loadAll()).map((e) => e.name),
      contains('agents.md'),
    );
    expect(await store.read('index'), contains('agents.md'));

    // …but the app refuses to let her delete it (any casing).
    await expectLater(store.delete('agents'), throwsArgumentError);
    await expectLater(store.delete('AGENTS.md'), throwsArgumentError);
    expect(await store.read('agents'), isNotNull);
  });
}
