import 'package:sky/app.dart';
import 'package:sky_core/sky_core.dart';

import 'fake_sky_engine.dart';

/// The app under test — a fake engine plus a [ChatDriver] over it,
/// the same wiring [main] uses. [initialSession] seeds the driver
/// like a restored session; the token budgets inject tiny compaction
/// triggers for tests.
SkyApp skyTestApp(
  FakeSkyEngine engine, {
  ChatSession? initialSession,
  int? triggerTokens,
  int? tailTokens,
}) =>
    SkyApp(
      engine: engine,
      driver: ChatDriver(
        engine,
        initialSession: initialSession,
        triggerTokens: triggerTokens ?? defaultCompactionTriggerTokens,
        tailTokens: tailTokens ?? defaultCompactionTailTokens,
      ),
    );
