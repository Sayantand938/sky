import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_flutter/app.dart';
import 'package:sky_flutter/data/sky_api.dart';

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
