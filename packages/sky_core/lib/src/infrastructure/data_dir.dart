import 'dart:io';

/// Resolves the base directory all Sky data lives under
/// (sky_settings.json, memory/, sessions/, reports/) — pure Dart,
/// shared by every frontend (Flutter app, headless CLI).
///
/// **Portable mode wins:** when the working directory already holds
/// Sky data, the cwd is used as-is — running from a folder next to a
/// data folder stays portable.
///
/// Otherwise the platform default applies:
/// - Android → the app's documents directory, provided by the caller
///   via [androidDocumentsDir] (path_provider is a Flutter plugin, so
///   the pure-Dart core cannot import it; the Flutter composition
///   root passes it, the CLI falls back to the cwd)
/// - Linux desktop → `$XDG_DATA_HOME/sky` (default
///   `~/.local/share/sky`), so an installed app never scatters data
///   into whatever directory it was launched from
/// - anything else → the cwd.
///
/// The returned directory is created if missing; the stores create
/// their own subdirectories on first write.
///
/// The optional parameters are testing seams — production calls use
/// the defaults (real cwd, real environment, real platform).
Future<Directory> resolveSkyDataDirCore({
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
    if (androidDocumentsDir == null) {
      // Pure-Dart frontends (the CLI) cannot ask path_provider; the
      // cwd is the only sane fallback there (e.g. Termux home).
      return current;
    }
    final docs = await androidDocumentsDir();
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
