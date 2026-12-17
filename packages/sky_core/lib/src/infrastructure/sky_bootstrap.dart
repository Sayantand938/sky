import '../domain/document_catalog.dart';
import 'dart:io';

import '../application/action_service.dart';
import '../application/chat_service.dart';
import '../application/context_snapshot_service.dart';
import '../application/pending_action_parker.dart';
import '../application/settings_service.dart';
import '../application/sky_backend.dart';
import 'calculator_tool.dart';
import 'chat_repository.dart';
import 'database.dart';
import 'database_backup.dart';
import 'database_query_tool.dart';
import 'finance_tools.dart';
import 'open_code_go_reply_engine.dart';
import 'pending_action_repository.dart';
import 'run_log_writer.dart';
import 'session_repository.dart';
import 'settings_repository.dart';
import 'session_tools.dart';
import 'transaction_repository.dart';

/// Opens the embedded Sky backend: backup/open/migrate the database, create
/// the documents folder, wire repositories/tools/engine/snapshot and return
/// the typed facade.
abstract final class SkyBootstrap {
  static Future<SkyBackend> open({
    required String dbFile,
    required String documentsDir,
    String? runLog,
    String? baseUrl,
    void Function(String)? log,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    DateTime Function()? now,
  }) async {
    final file = File(dbFile);
    file.parent.createSync(recursive: true);
    backupBeforeUpgrade(file, AppDatabase.currentSchemaVersion);
    final database = AppDatabase.file(file);

    final documents = Directory(documentsDir).absolute;
    documents.createSync(recursive: true);

    final runLogWriter = runLog == null ? null : RunLogWriter(runLog, now: now);
    void emit(String line) {
      log?.call(line);
      runLogWriter?.append(line);
    }

    final chatRepository = DriftChatRepository(database);
    final pendingActions = DriftPendingActionRepository(database);
    final sessions = DriftSessionRepository(database);
    final transactions = DriftTransactionRepository(database);

    final sessionTools = SessionTools(sessions, now: now);
    final financeTools = FinanceTools(transactions, now: now);
    final queryTools = DatabaseQueryTools(path: file.path);
    final tools = [
      ...financeTools.tools,
      ...sessionTools.tools,
      ...queryTools.tools,
      const CalculatorTool(),
    ];
    final schemaSummary = queryTools.schemaSummary();
    final snapshotService = ContextSnapshotService(
      sessions,
      transactions,
      // Document features are off for now. To restore them, pass
      // DocumentTools(root: documents.path) here and add its tools above.
      const _NoDocuments(),
      now: now,
    );
    final engine = OpenCodeGoReplyEngine(
      baseUrl: baseUrl,
      now: now,
      tools: tools,
      schemaSummary: schemaSummary,
      snapshot: snapshotService.build,
      actionParker: PendingActionParker(
        transactions: transactions,
        sessions: sessions,
        now: now,
      ),
      log: emit,
    );

    final settingsRepository = DriftSettingsRepository(database);
    final chatService = ChatService(
      chatRepository,
      engine: engine,
      actions: pendingActions,
      settings: settingsRepository,
      now: now,
    );
    final settingsService = SettingsService(settingsRepository);
    final actionService = ActionService(
      actions: pendingActions,
      messages: chatRepository,
      tools: tools,
      now: now,
    );

    var closed = false;
    return SkyBackend(
      chat: chatService,
      actions: actionService,
      settings: settingsService,
      onUnexpectedError: onUnexpectedError,
      onClose: () async {
        if (closed) return;
        closed = true;
        await engine.close();
        await database.close();
      },
    );
  }
}

class _NoDocuments implements DocumentCatalog {
  const _NoDocuments();

  @override
  Future<List<String>> listPaths({int limit = 1000}) async => const [];
}
