import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'package:sky/features/chat/chat_page.dart';
import 'package:sky/theme/app_theme.dart';
import 'package:sky/ui/ui.dart';

import 'helpers/fake_sky_backend.dart';

/// Report file cards: a sky bubble that is exactly a
/// `[[report:name.html]]` marker renders as an AppFileCard (not a
/// text bubble), and tapping Open invokes the injected callback.
void main() {
  Future<void> pumpChat(
    WidgetTester tester,
    FakeSkyBackend backend, {
    Future<String?> Function(String)? onOpenReport,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChatPage(
          preset: AppThemePreset.sky,
          onPresetChanged: (_) {},
          backend: backend,
          settings: SkySettings.defaults,
          onSettingsSaved: (_) {},
          onMessagesChanged: (_) {},
          onNewSession: () {},
          onOpenReport: onOpenReport,
        ),
      ),
    );
    await tester.pump(); // briefing post-frame callback
  }

  testWidgets('report marker bubble renders as a file card with Open',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => 'report ready ||| [[report:december-money.html]]',
    );
    final opened = <String>[];
    await pumpChat(
      tester,
      backend,
      onOpenReport: (name) async {
        opened.add(name);
        return null;
      },
    );

    await tester.enterText(find.byType(TextField), 'money report please');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    // First bubble lands immediately, the marker bubble after the
    // 600ms stagger.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));

    // The text part is a normal bubble…
    expect(find.text('report ready'), findsOneWidget);
    // …and the marker is a file card, not a text bubble.
    expect(find.byType(AppFileCard), findsOneWidget);
    expect(find.text('december-money.html'), findsOneWidget);
    expect(find.text('[[report:december-money.html]]'), findsNothing);

    // Tapping Open invokes the callback with the file name.
    await tester.tap(find.widgetWithText(AppButton, 'Open'));
    await tester.pump();
    expect(opened, ['december-money.html']);
  });

  testWidgets('marker on its own line without ||| still becomes a card',
      (tester) async {
    // Sky sometimes forgets the ||| delimiter before the marker —
    // the marker line must still split out as its own bubble.
    final backend = FakeSkyBackend(
      (_) async => 'Done — net **+₹42,000**.\n\n[[report:dec.html]]',
    );
    final opened = <String>[];
    await pumpChat(
      tester,
      backend,
      onOpenReport: (name) async {
        opened.add(name);
        return null;
      },
    );

    await tester.enterText(find.byType(TextField), 'report');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(AppFileCard), findsOneWidget);
    expect(find.text('dec.html'), findsOneWidget);
    // The text part stays a text bubble, marker text is not shown raw.
    expect(find.textContaining('net'), findsOneWidget);
    expect(find.textContaining('[[report:'), findsNothing);

    await tester.tap(find.widgetWithText(AppButton, 'Open'));
    await tester.pump();
    expect(opened, ['dec.html']);
  });

  testWidgets('open errors surface as a SnackBar', (tester) async {
    final backend = FakeSkyBackend(
      (_) async => '[[report:missing.html]]',
    );
    await pumpChat(
      tester,
      backend,
      onOpenReport: (_) async => 'no report named "missing.html"',
    );

    await tester.enterText(find.byType(TextField), 'report');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    await tester.tap(find.widgetWithText(AppButton, 'Open'));
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('no report named "missing.html"'), findsOneWidget);
  });

  testWidgets('without a callback the Open button is disabled',
      (tester) async {
    final backend = FakeSkyBackend(
      (_) async => '[[report:dec.html]]',
    );
    await pumpChat(tester, backend);

    await tester.enterText(find.byType(TextField), 'report');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(AppFileCard), findsOneWidget);
    final appButton =
        tester.widget<AppButton>(find.widgetWithText(AppButton, 'Open'));
    expect(appButton.onPressed, isNull);
  });
}
