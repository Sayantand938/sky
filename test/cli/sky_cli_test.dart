import 'dart:async';
import 'dart:io';

import 'package:sky/cli/sky_cli.dart';
import 'package:sky_core/sky_core.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_sky_backend.dart';
import '../helpers/fake_sky_engine.dart';

/// SkyCli — the headless frontend over the engine contract.
/// Driven fully in-memory: fake engine + captured output + a line
/// stream for the REPL.
void main() {
  late FakeSkyBackend backend;
  late FakeSkyEngine engine;
  late ChatDriver driver;
  late List<String> out;
  late List<String> err;
  late SkyCli cli;

  setUp(() {
    backend = FakeSkyBackend((_) async => 'hey you');
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    out = [];
    err = [];
    cli = SkyCli(
      engine,
      driver,
      printOut: out.add,
      printErr: err.add,
    );
  });

  /// Feeds [lines] through the REPL and returns the exit code.
  Future<int> repl(List<String> lines) =>
      cli.runRepl(Stream.fromIterable(lines));

  test('one-shot sends the message and prints the reply parts', () async {
    backend = FakeSkyBackend((_) async => 'first|||second');
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    cli = SkyCli(engine, driver, printOut: out.add, printErr: err.add);

    final code = await cli.runOneShot('hello');
    expect(code, SkyCli.exitOk);
    expect(out, ['first', 'second']);
    expect(err, isEmpty);
    expect(driver.session.messages.length, 3);
  });

  test('one-shot surfaces a ChatFailure on stderr with exit 1', () async {
    backend = FakeSkyBackend(
      (_) async => throw const ChatNetworkFailure('offline'),
    );
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    cli = SkyCli(engine, driver, printOut: out.add, printErr: err.add);

    final code = await cli.runOneShot('hello');
    expect(code, SkyCli.exitChatFailure);
    expect(err, ['offline']);
  });

  test('BYOK guard: live engine without a key exits 64', () async {
    final liveEngine = _LiveEngineNoKey(backend);
    final liveDriver = ChatDriver(liveEngine);
    final liveCli = SkyCli(
      liveEngine,
      liveDriver,
      printOut: out.add,
      printErr: err.add,
    );

    expect(await liveCli.runOneShot('hi'), SkyCli.exitUsage);
    expect(err.single, contains('API key'));
    expect(await liveCli.runRepl(Stream.fromIterable(['hi'])),
        SkyCli.exitUsage);
  });

  test('REPL: plain lines are sent, /exit stops with 0', () async {
    final code = await repl(['hello', '/exit', 'never sent']);
    expect(code, SkyCli.exitOk);
    expect(out, contains('hey you'));
    expect(backend.calls.length, 1);
  });

  test('REPL: prints the briefing on an empty session', () async {
    backend = FakeSkyBackend(
      (_) async => 'ok',
      briefingResponder: () async => 'morning briefing',
    );
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    cli = SkyCli(engine, driver, printOut: out.add, printErr: err.add);

    await repl(['/exit']);
    expect(out.first, 'morning briefing');
  });

  test('REPL: /new rotates the session', () async {
    await repl(['hello', '/new', '/exit']);
    expect(engine.createdSessions, hasLength(0)); // driver persists directly
    expect(driver.session.messages, isEmpty);
    expect(out, contains('New session started.'));
    // The pre-/new messages were persisted before rotation.
    expect(
      engine.sessionSaves.any((s) => s.messages.length == 2),
      isTrue,
    );
  });

  test('REPL: /cls clears messages but keeps the session', () async {
    await repl(['hello', '/exit']);
    final id = driver.session.id;
    expect(driver.session.messages, hasLength(2));

    await repl(['/cls', '/exit']);
    expect(driver.session.messages, isEmpty);
    expect(out, contains('Conversation cleared.'));
    expect(driver.session.id, id);
  });

  test('REPL: unknown command complains, help lists commands', () async {
    await repl(['/bogus', '/help', '/exit']);
    expect(err.single, contains('Unknown command'));
    expect(out.any((l) => l.contains('/export')), isTrue);
  });

  test('REPL: /export writes the archive to the given path', () async {
    final temp = await Directory.systemTemp.createTemp('sky_cli_test');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/archive.json';
    engine.exportArchive =
        '{"app":"sky","version":1,"files":{"memory/a.md":"x"}}';

    await repl(['/export $path', '/exit']);
    expect(out, contains('Exported 1 files to $path'));
    expect(await File(path).readAsString(), engine.exportArchive);
  });

  test('REPL: /import asks for confirmation, "yes" imports', () async {
    final temp = await Directory.systemTemp.createTemp('sky_cli_test');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/archive.json';
    await File(path).writeAsString(
      '{"app":"sky","version":1,"files":{"memory/a.md":"x"}}',
    );
    engine.importResult = 1;

    await repl(['/import $path', 'yes', '/exit']);
    expect(engine.imports, hasLength(1));
    expect(out, contains('Imported 1 files.'));
  });

  test('REPL: /import with any other answer cancels', () async {
    final temp = await Directory.systemTemp.createTemp('sky_cli_test');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/archive.json';
    await File(path).writeAsString('{"app":"sky","version":1,"files":{}}');

    await repl(['/import $path', 'no', '/exit']);
    expect(engine.imports, isEmpty);
    expect(out, contains('Cancelled.'));
  });

  test('REPL: /import without a path shows usage', () async {
    await repl(['/import', '/exit']);
    expect(err.single, contains('Usage: /import'));
  });

  test('REPL: report marker parts print a saved-report note', () async {
    backend = FakeSkyBackend((_) async => '[[report:weekly.html]]');
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    cli = SkyCli(engine, driver, printOut: out.add, printErr: err.add);

    await repl(['report please', '/exit']);
    expect(out, contains('Report saved: weekly.html (in the reports/ folder)'));
  });

  test('REPL: a ChatFailure prints the error and keeps running', () async {
    var calls = 0;
    backend = FakeSkyBackend((_) async {
      calls++;
      if (calls == 1) throw const ChatRateLimitFailure('slow down');
      return 'fine now';
    });
    engine = FakeSkyEngine(backend);
    driver = ChatDriver(engine);
    cli = SkyCli(engine, driver, printOut: out.add, printErr: err.add);

    final code = await repl(['one', 'two', '/exit']);
    expect(code, SkyCli.exitOk);
    expect(err, ['slow down']);
    expect(out, contains('fine now'));
  });
}

/// A fake engine that claims to be live with an empty API key —
/// exercises the BYOK guard without real infrastructure.
class _LiveEngineNoKey extends FakeSkyEngine {
  _LiveEngineNoKey(super._backend);

  @override
  bool get isLive => true;
}
