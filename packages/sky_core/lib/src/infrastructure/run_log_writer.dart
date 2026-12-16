import 'dart:io';

/// Best-effort append-only writer for per-run stats lines.
class RunLogWriter {
  RunLogWriter(this.path, {DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final String path;
  final DateTime Function() _now;

  void append(String line) {
    try {
      final file = File(path);
      file.parent.createSync(recursive: true);
      final timestamp = _now().toUtc().toIso8601String();
      file.writeAsStringSync(
        '$timestamp $line\n',
        mode: FileMode.append,
        flush: true,
      );
    } on Object {
      // Run logging must never take down the server.
    }
  }
}
