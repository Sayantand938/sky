import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'helpers/test_app.dart';
import 'package:sky/ui/ui.dart';

import 'helpers/fake_sky_backend.dart';
import 'helpers/fake_sky_engine.dart';

void main() {
  testWidgets('sending a message gets Sky\'s reply from the backend', (
    tester,
  ) async {
    final completer = Completer<String>();
    final backend = FakeSkyBackend((_) => completer.future);
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.enterText(find.byType(TextField), 'ping');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    // My message lands, the request is in flight, Sky is "typing".
    expect(find.text('ping'), findsOneWidget);
    expect(find.byType(AppTypingIndicator), findsOneWidget);
    expect(backend.calls.length, 1);
    expect(backend.calls.first.last.text, 'ping');

    // The reply arrives and typing stops.
    completer.complete('pong 🏓');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('pong 🏓'), findsOneWidget);
    expect(find.byType(AppTypingIndicator), findsNothing);
  });

  testWidgets('the whole conversation history goes to the backend', (
    tester,
  ) async {
    final backend = FakeSkyBackend((_) async => 'reply');
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.enterText(find.byType(TextField), 'first');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'second');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();

    expect(backend.calls.length, 2);
    // The second call carries the first exchange plus the new message.
    final history = backend.calls[1];
    expect(history.map((m) => m.text), ['first', 'reply', 'second']);
    expect(history.map((m) => m.author), [
      MessageAuthor.me,
      MessageAuthor.sky,
      MessageAuthor.me,
    ]);
  });

  testWidgets('an empty message is not sent', (tester) async {
    final backend = FakeSkyBackend((_) async => 'reply');
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(find.byType(AppTypingIndicator), findsNothing);
    expect(backend.calls, isEmpty);
  });

  testWidgets('backend failure surfaces as a SnackBar', (tester) async {
    final backend = FakeSkyBackend(
      (_) async => throw const ChatNetworkFailure(),
    );
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Network error — check your connection'),
      findsOneWidget,
    );
    expect(find.byType(AppTypingIndicator), findsNothing);

    // Let the SnackBar's display timer fire so the test ends clean.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('message box keeps focus after sending (continuous chat)', (
    tester,
  ) async {
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'reply'))),
    );

    FocusNode inputNode() =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!;

    // Send via the button — focus must stay in the field.
    await tester.enterText(find.byType(TextField), 'ping');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(inputNode().hasFocus, isTrue);

    // Send via the keyboard action — focus must survive that too.
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(inputNode().hasFocus, isTrue);
    expect(find.text('hello'), findsOneWidget);
    await tester.pump();
  });

  testWidgets('pressing / focuses the message box', (tester) async {
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'reply'))),
    );

    FocusNode inputNode() =>
        tester.widget<TextField>(find.byType(TextField)).focusNode!;

    expect(inputNode().hasFocus, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.pump();

    expect(inputNode().hasFocus, isTrue);
  });

  testWidgets('/cls clears screen and context; next chat starts fresh', (
    tester,
  ) async {
    final backend = FakeSkyBackend((_) async => 'reply');
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.enterText(find.byType(TextField), 'first');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('reply'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '/cls');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();

    // Screen wiped; the command itself never reached the backend.
    expect(find.text('first'), findsNothing);
    expect(find.text('reply'), findsNothing);
    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(backend.calls.length, 1);

    // The next message starts a fresh context.
    await tester.enterText(find.byType(TextField), 'second');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();
    expect(backend.calls.length, 2);
    expect(backend.calls[1].map((m) => m.text), ['second']);
  });

  testWidgets('/clear discards in-flight replies', (tester) async {
    final completer = Completer<String>();
    final backend = FakeSkyBackend((_) => completer.future);
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    // Send a message — request in flight.
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(find.text('hello'), findsOneWidget);

    // Clear before the reply lands.
    await tester.enterText(find.byType(TextField), '/clear');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(find.text('hello'), findsNothing);
    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(backend.calls.length, 1);

    // The stale reply must not repopulate the cleared screen.
    completer.complete('late reply');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('late reply'), findsNothing);
    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(find.byType(AppTypingIndicator), findsNothing);
  });

  testWidgets('all icons use BMP codepoints', (tester) async {
    // Regression guard: non-BMP MaterialIcons codepoints render as
    // the wrong glyph on Linux desktop (flutter/flutter#132122).
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'reply'))),
    );

    final icons = tester.widgetList<Icon>(find.byType(Icon)).toList();
    expect(icons, isNotEmpty);
    for (final icon in icons) {
      expect(icon.icon, isNotNull);
      expect(icon.icon!.codePoint, lessThan(0x10000));
    }
  });

  testWidgets('Sky initiates a fresh session with a briefing', (
    tester,
  ) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder:
          () async => 'You have 2 open tasks and a running timer.',
    );
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));
    await tester.pumpAndSettle();

    // Her message lands unprompted — the user never said anything.
    expect(
      find.text('You have 2 open tasks and a running timer.'),
      findsOneWidget,
    );
    expect(find.text('No messages yet — say hi to Sky!'), findsNothing);
  });

  testWidgets('briefing failure stays silent on launch', (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'reply',
      briefingResponder:
          () async => throw const ChatNetworkFailure(),
    );
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));
    await tester.pumpAndSettle();

    expect(find.text('No messages yet — say hi to Sky!'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('multi-part replies arrive as separate bubbles', (
    tester,
  ) async {
    final backend = FakeSkyBackend(
      (_) async => 'first thought|||second thought',
    );
    await tester.pumpWidget(skyTestApp(FakeSkyEngine(backend)));

    await tester.enterText(find.byType(TextField), 'hi');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The first bubble lands with the reply…
    expect(find.text('first thought'), findsOneWidget);
    expect(find.text('second thought'), findsNothing);

    // …and the next one a beat later — human texting rhythm.
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('second thought'), findsOneWidget);
    expect(find.byType(AppTypingIndicator), findsNothing);
  });
}
