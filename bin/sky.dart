import 'dart:convert';
import 'dart:io';

import 'package:sky/cli/sky_cli.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

/// The headless Sky CLI — composition root.
///
/// Usage:
///   dart run bin/sky.dart "message"   # one-shot: send, print, exit
///   dart run bin/sky.dart             # REPL on stdin
///
/// Data lives in the same place as the GUI app (portable cwd when it
/// holds Sky data, else the platform default) — see
/// resolveSkyDataDirCore. AI configuration is read from
/// sky_settings.json there (BYOK — bring your own key).
Future<void> main(List<String> args) async {
  final dataDir = await resolveSkyDataDirCore();
  final engine = await MistralSkyEngine.create(dataDir: dataDir);
  await engine.seedMemory();

  final driver = ChatDriver(engine);
  await driver.load();

  final cli = SkyCli(
    engine,
    driver,
    printOut: print,
    printErr: (line) => stderr.writeln(line),
  );

  final code = args.isNotEmpty
      ? await cli.runOneShot(args.join(' '))
      : await cli.runRepl(
          stdin
              .transform(utf8.decoder)
              .transform(const LineSplitter()),
        );
  exitCode = code;
}
