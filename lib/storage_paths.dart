import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Resolves the base directory all Sky data lives under
/// (sky_settings.json, memory/, sessions/, reports/).
///
/// **Portable mode wins:** when the working directory already holds
/// Sky data, the cwd is used as-is — `flutter run` from the project
/// root keeps reading the existing project-root data, and a copy of
/// the app next to a data folder stays portable.
///
/// Otherwise the platform default applies:
/// - Android → the app's documents directory (cwd is `/` there,
///   which is read-only — relative paths would crash on first write)
/// - Linux desktop → `$XDG_DATA_HOME/sky` (default
///   `~/.local/share/sky`), so an installed AppImage never scatters
///   data into whatever directory it was launched from
/// - anything else → the cwd.
///
/// The returned directory is created if missing; the stores create
/// their own subdirectories on first write.
///
/// The optional parameters are testing seams — production calls use
/// the defaults (real cwd, real environment, real platform).
Future<Directory> resolveSkyDataDir({
  Directory? cwd,
  Map<String, String>? environment,
  bool? isAndroid,
  bool? isLinux,
  Future<Directory> Function()? androidDocumentsDir,
}) async {
  final current = cwd ?? Directory.current;
  if (await _holdsSkyData(current)) return current;

  final env = environment ?? Platform.environment;
  if (isAndroid ?? Platform.isAndroid) {
    final docs =
        await (androidDocumentsDir ?? getApplicationDocumentsDirectory)();
    return _ensure(Directory('${docs.path}/sky'));
  }
  if (isLinux ?? Platform.isLinux) {
    final home = env['HOME'] ?? '.';
    final dataHome = env['XDG_DATA_HOME'] ?? '$home/.local/share';
    return _ensure(Directory('$dataHome/sky'));
  }
  return current;
}

Future<bool> _holdsSkyData(Directory dir) async {
  if (await File('${dir.path}/sky_settings.json').exists()) return true;
  if (await Directory('${dir.path}/memory').exists()) return true;
  if (await Directory('${dir.path}/sessions').exists()) return true;
  return false;
}

Directory _ensure(Directory dir) {
  if (!dir.existsSync()) dir.createSync(recursive: true);
  return dir;
}
