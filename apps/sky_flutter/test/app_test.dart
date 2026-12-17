import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_flutter/app.dart';
import 'package:sky_flutter/data/sky_api.dart';
import 'package:sky_flutter/shared/ui/sky_markdown.dart';

import 'test_support.dart';

void main() {
  testWidgets('startup shows loading then the shell and closes on dispose', (
    tester,
  ) async {
    final api = FakeSkyApi();
    final gate = Completer<SkyApi>();
    await tester.pumpWidget(
      SkyApp(
        openBackend: () => gate.future,
        settingsStore: MemorySettingsStore(theme: 'light'),
      ),
    );
    expect(find.text('Opening Sky…'), findsOneWidget);
    gate.complete(api);
    await tester.pumpAndSettle();
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(api.closed, isFalse);

    await tester.tap(find.text('No messages yet.'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(api.closed, isTrue);
  });

  testWidgets('system Back leaves Settings instead of closing the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      SkyApp(
        openBackend: () async => FakeSkyApi(),
        settingsStore: MemorySettingsStore(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('header-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsNothing);
    expect(find.text('No messages yet.'), findsOneWidget);
  });

  testWidgets('a wide table scrolls sideways without splitting words', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      testApp(
        const SkyMarkdown(
          '| Date | Amount | Type | Category | Method | Place |\n'
          '|---|---|---|---|---|---|\n'
          '| 2026-12-16 | ₹40,000.00 | income | salary | unspecified | — |',
        ),
      ),
    );
    final table = tester.getSize(find.byType(Table));
    expect(table.width, greaterThan(360));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
      ),
      findsOneWidget,
    );

    final before = tester.getTopLeft(find.byType(Table)).dx;
    await tester.drag(
      find.byType(Table),
      const Offset(-200, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(Table)).dx, lessThan(before));
  });

  testWidgets('startup failure shows the error and Retry opens the backend', (
    tester,
  ) async {
    final api = FakeSkyApi();
    var attempts = 0;
    await tester.pumpWidget(
      SkyApp(
        openBackend: () async {
          attempts++;
          if (attempts == 1) throw StateError('db locked');
          return api;
        },
        settingsStore: MemorySettingsStore(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sky could not start.'), findsOneWidget);
    expect(find.textContaining('db locked'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No messages yet.'), findsOneWidget);
    expect(attempts, 2);
  });
}
