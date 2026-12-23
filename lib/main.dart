import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import 'app.dart';
import 'secrets.dart';

/// Entry point — loads the saved AI configuration (API key, model)
/// and the latest chat session before the first frame.
///
/// First run seeds the API key from the gitignored lib/secrets.dart;
/// afterwards sky_settings.json (gitignored, edited on the settings
/// page) wins. The file lives next to memory/ — never inside it, so
/// the key never reaches the model's context. The provider is fixed
/// to Mistral; the model is Flash 5 or Nano 5.
///
/// Sessions persist in sessions/ (gitignored): the latest one is
/// restored on launch, `/new` starts a fresh one (old files kept),
/// `/cls` clears the current session's messages.
Future<void> main() async {
  final settingsStore = SettingsStore(File(SettingsStore.fileName));
  final settings = await settingsStore.load(
    fallback: SkySettings(apiKey: mistralApiKey),
  );
  final sessionStore = SessionStore(Directory(SessionStore.dirName));
  final session =
      await sessionStore.loadLatest() ?? await sessionStore.create();
  runApp(
    SkyApp(
      initialSettings: settings,
      onSettingsSaved: (s) => unawaited(settingsStore.save(s)),
      initialSession: session,
      onSessionSaved: (s) => sessionStore.save(s),
    ),
  );
}
