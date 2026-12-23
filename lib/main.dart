import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:marionette_flutter/marionette_flutter.dart';
import 'package:marionette_material/marionette_material.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_core/sky_core_infra.dart';

import 'app.dart';
import 'storage_paths.dart';

/// Entry point — the composition root. This is the ONLY app-layer
/// file that imports infrastructure (sky_core_infra.dart): it
/// resolves the data directory, builds the pure engine
/// (MistralSkyEngine — which owns every store and the Mistral
/// backend), seeds Sky's memory, then builds the ChatDriver (the
/// single source of truth for conversation state) over the engine,
/// loads the latest session into it, and hands both to the UI
/// through the contracts.
///
/// Everything below this line depends only on the contract:
/// lib/app.dart and the features import just the pure sky_core.dart
/// barrel (AGENTS.md rule 2), so the engine is reusable by any
/// frontend — a headless CLI, another UI, tests with a fake.
///
/// All data lives under one base directory (see storage_paths.dart):
/// the cwd when it already holds Sky data (portable/dev mode), the
/// app documents dir on Android, ~/.local/share/sky on Linux.
///
/// **BYOK — no key is embedded in the app.** First run starts with an
/// empty configuration; the user pastes their own Mistral API key on
/// the settings page, which the engine persists to sky_settings.json
/// (gitignored) under the data directory — next to memory/, never
/// inside it, so the key never reaches the model's context. The
/// provider is fixed to Mistral; the model is Flash 5 or Nano 5.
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
  final engine = await MistralSkyEngine.create(dataDir: dataDir);
  await engine.seedMemory();
  final driver = ChatDriver(engine);
  await driver.load();
  runApp(
    kDebugMode
        ? MarionetteDeviceConfig(
            child: SkyApp(engine: engine, driver: driver),
          )
        : SkyApp(engine: engine, driver: driver),
  );
}
