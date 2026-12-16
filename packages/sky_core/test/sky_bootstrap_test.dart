import 'dart:io';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('SkyBootstrap.open wires the real core and closes cleanly', () async {
    final temp = Directory.systemTemp.createTempSync('sky-bootstrap-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final dbFile = '${temp.path}/data/sky.db';
    final docs = '${temp.path}/data/documents';
    final runLog = '${temp.path}/data/runs.log';

    final backend = await SkyBootstrap.open(
      dbFile: dbFile,
      documentsDir: docs,
      runLog: runLog,
      now: () => DateTime.utc(2026, 12, 15, 10),
    );
    try {
      final page = await backend.loadChat();
      expect(page.messages, isEmpty);
      expect(page.totalMessages, 0);
      expect(backend.contract.defaultModel, ReplyEngine.defaultModel);
      expect(File(dbFile).existsSync(), isTrue);
      expect(Directory(docs).existsSync(), isTrue);
      await expectLater(
        backend.cancelAction('missing'),
        throwsA(isA<ApiFailure>()
            .having((e) => e.statusCode, 'status', 404)),
      );
    } finally {
      await backend.close();
      await backend.close();
    }
  });
}
