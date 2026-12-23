import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'package:sky/app.dart';

import 'helpers/fake_sky_backend.dart';

void main() {
  ChatMessage msg(int id, MessageAuthor author, String text) =>
      ChatMessage(
        id: id,
        author: author,
        text: text,
        sentAt: DateTime.utc(2026, 12, 23),
      );

  testWidgets('restores session messages on launch', (tester) async {
    final session = ChatSession.create().copyWith(
      messages: [
        msg(1, MessageAuthor.me, 'hi'),
        msg(2, MessageAuthor.sky, 'hello!'),
      ],
    );
    await tester.pumpWidget(
      SkyApp(
        backend: FakeSkyBackend((_) async => 'reply'),
        initialSession: session,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('hi'), findsOneWidget);
    expect(find.text('hello!'), findsOneWidget);
  });

  testWidgets('message changes are reported for persistence', (
    tester,
  ) async {
    final saved = <ChatSession>[];
    final session = ChatSession.create();
    await tester.pumpWidget(
      SkyApp(
        backend: FakeSkyBackend((_) async => 'pong'),
        initialSession: session,
        onSessionSaved: (s) async {
          saved.add(s);
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ping');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(saved, isNotEmpty);
    expect(saved.last.id, session.id);
    expect(saved.last.messages.map((m) => m.text), ['ping', 'pong']);
  });

  testWidgets('/new starts a fresh session; the old one is kept', (
    tester,
  ) async {
    final saved = <ChatSession>[];
    final session = ChatSession.create();
    await tester.pumpWidget(
      SkyApp(
        backend: FakeSkyBackend((_) async => 'pong'),
        initialSession: session,
        onSessionSaved: (s) async {
          saved.add(s);
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ping');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '/new');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    // UI cleared.
    expect(find.text('ping'), findsNothing);
    expect(
      find.text('No messages yet — say hi to Sky!'),
      findsOneWidget,
    );

    // The old session was saved with its messages; a fresh empty
    // session followed.
    final oldSaves = saved.where((s) => s.id == session.id).toList();
    expect(oldSaves, isNotEmpty);
    expect(oldSaves.last.messages.map((m) => m.text), ['ping', 'pong']);
    final fresh = saved.where((s) => s.id != session.id).toList();
    expect(fresh, isNotEmpty);
    expect(fresh.last.messages, isEmpty);
  });

  testWidgets('/cls clears messages but keeps the same session', (
    tester,
  ) async {
    final saved = <ChatSession>[];
    final session = ChatSession.create();
    await tester.pumpWidget(
      SkyApp(
        backend: FakeSkyBackend((_) async => 'pong'),
        initialSession: session,
        onSessionSaved: (s) async {
          saved.add(s);
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ping');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '/cls');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('ping'), findsNothing);
    // No new session id was ever saved — same session throughout.
    expect(saved.every((s) => s.id == session.id), isTrue);
    expect(saved.last.messages, isEmpty);
  });
}
