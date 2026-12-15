import 'package:sky_server/src/domain/repositories.dart';
import 'package:sky_server/src/domain/session.dart';
import 'package:sky_server/src/infrastructure/database.dart';
import 'package:sky_server/src/infrastructure/session_repository.dart';
import 'package:test/test.dart';

part 'session_repository_test_1.dart';
part 'session_repository_test_2.dart';
part 'session_repository_test_3.dart';

Session _session({
  required String id,
  required DateTime startedAt,
  DateTime? stoppedAt,
  String? description,
  String category = 'general',
  List<String> tags = const [],
}) =>
    Session(
      id: id,
      startedAt: startedAt.toUtc(),
      stoppedAt: stoppedAt?.toUtc(),
      description: description,
      category: category,
      tags: tags,
      createdAt: startedAt.toUtc(),
      updatedAt: (stoppedAt ?? startedAt).toUtc(),
    );

late AppDatabase db;
  late SessionRepository repository;

void main() {
  setUp(() {
    db = AppDatabase.memory();
    repository = DriftSessionRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  _registerSessionCrud();
  _registerSessionList();
  _registerSessionRules();
}
