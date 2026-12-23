import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';

import 'helpers/test_app.dart';
import 'package:sky/theme/app_theme.dart';

import 'helpers/fake_sky_backend.dart';
import 'helpers/fake_sky_engine.dart';

void main() {
  testWidgets('settings offers 3 themes and switching updates the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'hi'))),
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Sky'), findsOneWidget);

    // The theme section sits below the AI configuration — scroll the
    // (lazy) settings list down until the rows are built.
    final list = find.byKey(const Key('settingsList'));
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.drag(list, const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(find.text('Forest'), findsOneWidget);
    expect(find.text('Sunset'), findsOneWidget);

    await tester.tap(find.text('Forest'));
    await tester.pumpAndSettle();

    // SkyApp rebuilt MaterialApp with the Forest preset's scheme.
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final expected = ColorScheme.fromSeed(
      seedColor: AppThemePreset.forest.seedColor,
      brightness: Brightness.light,
    );
    expect(app.theme?.colorScheme.primary, expected.primary);
  });

  testWidgets('only the two Mistral models are offered', (tester) async {
    await tester.pumpWidget(
      skyTestApp(FakeSkyEngine(FakeSkyBackend((_) async => 'hi'))),
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Mistral Flash 5'), findsOneWidget);
    expect(find.text('Mistral Nano 5'), findsOneWidget);
    // Provider choice is gone — Mistral only.
    expect(find.text('OpenRouter'), findsNothing);
    expect(find.text('Custom endpoint'), findsNothing);
  });

  testWidgets('AI settings are prefilled and save reports the edits', (
    tester,
  ) async {
    final engine = FakeSkyEngine(
      FakeSkyBackend((_) async => 'hi'),
      settings: const SkySettings(apiKey: 'old-key'),
    );
    await tester.pumpWidget(skyTestApp(engine));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    // API key prefilled; the model defaults to Nano 5.
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .controller
          ?.text,
      'old-key',
    );

    await tester.enterText(find.byType(TextField), 'new-key');
    await tester.tap(find.text('Mistral Flash 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final saved = engine.settingsSaves;
    expect(saved, isNotEmpty);
    expect(saved.last.apiKey, 'new-key');
    expect(saved.last.model, SkyModel.flash5);
    expect(engine.settings.apiKey, 'new-key');
    expect(find.text('Settings saved'), findsOneWidget);
  });

  testWidgets('save validates: empty API key is rejected', (tester) async {
    final engine = FakeSkyEngine(
      FakeSkyBackend((_) async => 'hi'),
      settings: const SkySettings(apiKey: 'k'),
    );
    await tester.pumpWidget(skyTestApp(engine));

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(engine.settingsSaves, isEmpty);
    expect(find.text('API key is required'), findsOneWidget);
  });
}
