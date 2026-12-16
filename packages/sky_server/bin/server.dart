import 'package:sky_core/sky_core.dart';
import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:sky_server/src/config.dart';
import 'package:sky_server/src/http/handler.dart';

Future<void> main() async {
  final env = Platform.environment;
  final config = ServerConfig.fromEnvironment(env);
  final now = DateTime.now();
  stdout.writeln('time zone: ${now.timeZoneName} (${now.timeZoneOffset})');

  final backend = await SkyBootstrap.open(
    dbFile: config.dbFile,
    documentsDir: config.documentsDir,
    runLog: config.runLog,
    baseUrl: config.baseUrl,
    log: stdout.writeln,
    onUnexpectedError: (error, stack) {
      stderr.writeln('stream error: $error\n$stack');
    },
  );
  stdout.writeln('database: ${config.dbFile}');
  stdout.writeln('model: ${ReplyEngine.defaultModel}');
  stdout.writeln('documents: ${Directory(config.documentsDir).absolute.path}');

  final server = await shelf_io.serve(
    createHandler(AppServices(backend: backend)),
    config.host,
    config.port,
  );
  stdout.writeln('listening on http://${server.address.host}:${server.port}');

  var closing = false;
  Future<void> shutdown(ProcessSignal _) async {
    if (closing) return;
    closing = true;
    await server.close();
    await backend.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  ProcessSignal.sigterm.watch().listen(shutdown);
}
