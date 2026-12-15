import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/database_backup.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:sky_server/src/domain/reply_engine.dart';

Future<void> main() async {
  final env = Platform.environment;
  final now = DateTime.now();
  stdout.writeln('time zone: ${now.timeZoneName} (${now.timeZoneOffset})');

  final file = File(env['SKY_DB_FILE'] ?? 'data/sky.db');
  file.parent.createSync(recursive: true);
  backupBeforeUpgrade(file, AppDatabase.currentSchemaVersion);
  final database = AppDatabase.file(file);
  stdout.writeln('database: ${file.path}');

  stdout.writeln('model: ${ReplyEngine.defaultModel}');

  final server = await shelf_io.serve(
    createHandler(AppServices(
      chat: ChatService(
        DriftChatRepository(database),
        engine: OpenCodeGoReplyEngine(
          baseUrl: env['OPENCODE_GO_BASE_URL'],
        ),
      ),
    )),
    env['HOST'] ?? '127.0.0.1',
    int.tryParse(env['PORT'] ?? '') ?? 8080,
  );
  stdout.writeln('listening on http://${server.address.host}:${server.port}');

  var closing = false;
  Future<void> shutdown(ProcessSignal _) async {
    if (closing) return;
    closing = true;
    await server.close();
    await database.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  ProcessSignal.sigterm.watch().listen(shutdown);
}
