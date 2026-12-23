import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core_infra.dart';

/// Flutter facade over [resolveSkyDataDirCore] — the pure-Dart core
/// owns the resolution logic; this wrapper only injects the one
/// platform capability the core cannot import (path_provider's
/// documents directory on Android). See the core helper for the full
/// resolution rules.
///
/// The optional parameters are testing seams — production calls use
/// the defaults (real cwd, real environment, real platform).
Future<Directory> resolveSkyDataDir({
  Directory? cwd,
  Map<String, String>? environment,
  bool? isAndroid,
  bool? isLinux,
  Future<Directory> Function()? androidDocumentsDir,
}) =>
    resolveSkyDataDirCore(
      cwd: cwd,
      environment: environment,
      isAndroid: isAndroid,
      isLinux: isLinux,
      androidDocumentsDir:
          androidDocumentsDir ?? getApplicationDocumentsDirectory,
    );
