import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:marionette_material/marionette_material.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import 'app.dart';
import 'storage_paths.dart';

/// Entry point — loads the saved AI configuration (API key, model)
/// and the latest chat session before the first frame.
///
/// All data lives under one base directory (see storage_paths.dart):
/// the cwd when it already holds Sky data (portable/dev mode), the
/// app documents dir on Android, ~/.local/share/sky on Linux.
///
/// **BYOK — no key is embedded in the app.** First run starts with an
/// empty configuration; the user pastes their own Mistral API key on
/// the settings page, which persists to sky_settings.json (gitignored)
/// under the data directory — next to memory/, never inside it, so
/// the key never reaches the model's context. The provider is fixed
/// to Mistral; the model is Flash 5 or Nano 5.
///
/// Sessions persist in sessions/ (gitignored): the latest one is
/// restored on launch, `/new` starts a fresh one (old files kept),
/// `/cls` clears the current session's messages.
/// Debug builds install the Marionette binding (agent-driven UI inspection
/// over the VM service) with material_ui widget support, and wrap the root
/// in MarionetteDeviceConfig so text-scale/brightness sweeps work. Release
/// builds are untouched — kDebugMode is a compile-time constant.
Future<void> main() async {
  if (kDebugMode) {
    MarionetteBinding.ensureInitialized(
      const MarionetteConfiguration().withMaterialUi(),
    );
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  final dataDir = await resolveSkyDataDir();
  final settingsStore = SettingsStore(
    File('${dataDir.path}/${SettingsStore.fileName}'),
  );
  final settings = await settingsStore.load(
    fallback: SkySettings.defaults,
  );
  final sessionStore = SessionStore(
    Directory('${dataDir.path}/${SessionStore.dirName}'),
  );
  final session =
      await sessionStore.loadLatest() ?? await sessionStore.create();
  runApp(
    kDebugMode
        ? MarionetteDeviceConfig(
            child: SkyApp(
              dataDir: dataDir,
              initialSettings: settings,
              onSettingsSaved: (s) => unawaited(settingsStore.save(s)),
              initialSession: session,
              onSessionSaved: (s) => sessionStore.save(s),
            ),
          )
        : SkyApp(
            dataDir: dataDir,
            initialSettings: settings,
            onSettingsSaved: (s) => unawaited(settingsStore.save(s)),
            initialSession: session,
            onSessionSaved: (s) => sessionStore.save(s),
          ),
  );
}
