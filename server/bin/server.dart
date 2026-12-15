import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:sky_server/src/application/action_service.dart';
import 'package:sky_server/src/config.dart';
import 'package:sky_server/src/application/chat_service.dart';
import 'package:sky_server/src/application/context_snapshot_service.dart';
import 'package:sky_server/src/application/pending_action_parker.dart';
import 'package:sky_server/src/domain/reply_engine.dart';
import 'package:sky_server/src/http/handler.dart';
import 'package:sky_server/src/infrastructure/chat_repository.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/database_backup.dart';
import 'package:sky_server/src/infrastructure/calculator_tool.dart';
import 'package:sky_server/src/infrastructure/database_query_tool.dart';
import 'package:sky_server/src/infrastructure/document_tools.dart';
import 'package:sky_server/src/infrastructure/finance_tools.dart';
import 'package:sky_server/src/infrastructure/open_code_go_reply_engine.dart';
import 'package:sky_server/src/infrastructure/pending_action_repository.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:sky_server/src/infrastructure/session_tools.dart';
import 'package:sky_server/src/infrastructure/transaction_repository.dart';

Future<void> main() async {
  final env = Platform.environment;
  final config = ServerConfig.fromEnvironment(env);
  final runLog = RunLogWriter(config.runLog);
  final now = DateTime.now();
  stdout.writeln('time zone: ${now.timeZoneName} (${now.timeZoneOffset})');

  final file = File(config.dbFile);
  file.parent.createSync(recursive: true);
  backupBeforeUpgrade(file, AppDatabase.currentSchemaVersion);
  final database = AppDatabase.file(file);
  stdout.writeln('database: ${file.path}');

  stdout.writeln('model: ${ReplyEngine.defaultModel}');

  final documentsDir = Directory(config.documentsDir).absolute;
  documentsDir.createSync(recursive: true);
  final documentTools = DocumentTools(root: documentsDir.path);
  stdout.writeln('documents: ${documentsDir.path}');

  final chatRepository = DriftChatRepository(database);
  final pendingActions = DriftPendingActionRepository(database);
  final sessions = DriftSessionRepository(database);
  final transactions = DriftTransactionRepository(database);

  final sessionTools = SessionTools(sessions);
  final financeTools = FinanceTools(transactions);
  final queryTools = DatabaseQueryTools(path: file.path);
  final tools = [
    ...financeTools.tools,
    ...sessionTools.tools,
    ...documentTools.tools,
    ...queryTools.tools,
    const CalculatorTool(),
  ];
  final schemaSummary = queryTools.schemaSummary();
  final snapshotService = ContextSnapshotService(
    sessions,
    transactions,
    documentTools,
  );
  final engine = OpenCodeGoReplyEngine(
    baseUrl: config.baseUrl,
    tools: tools,
    schemaSummary: schemaSummary,
    snapshot: snapshotService.build,
    actionParker: PendingActionParker(
      transactions: transactions,
      sessions: sessions,
    ),
    log: (line) {
      stdout.writeln(line);
      runLog.append(line);
    },
  );

  final server = await shelf_io.serve(
    createHandler(AppServices(
      chat: ChatService(
        chatRepository,
        engine: engine,
        actions: pendingActions,
      ),
      actions: ActionService(
        actions: pendingActions,
        messages: chatRepository,
        tools: tools,
      ),
    )),
    config.host,
    config.port,
  );
  stdout.writeln('listening on http://${server.address.host}:${server.port}');

  var closing = false;
  Future<void> shutdown(ProcessSignal _) async {
    if (closing) return;
    closing = true;
    await server.close();
    await engine.close();
    await database.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  ProcessSignal.sigterm.watch().listen(shutdown);
}
