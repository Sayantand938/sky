/// Sky core — public barrel: domain + application only.
///
/// Pure Dart: no flutter, no dart:ui, no dart:io in here. Infrastructure
/// (Drift, HTTP, file system) is exported from the separate
/// sky_core_infra.dart barrel so pure consumers never pull it in.
library;

export 'src/application/chat_driver.dart';
export 'src/application/contract.dart';
export 'src/application/engine.dart';
export 'src/application/sky_persona.dart';
export 'src/domain/calculator.dart';
export 'src/domain/chat_message.dart';
export 'src/domain/chat_session.dart';
export 'src/domain/context_compactor.dart';
export 'src/domain/finance.dart';
export 'src/domain/goal.dart';
export 'src/domain/journal.dart';
export 'src/domain/memory_patch.dart';
export 'src/domain/periods.dart';
export 'src/domain/sky_settings.dart';
export 'src/domain/task.dart';
export 'src/domain/time.dart';
