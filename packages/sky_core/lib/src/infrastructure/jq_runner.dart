import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Runs read-only jq queries over the app-maintained JSON tracking
/// files.
///
/// Infrastructure layer — the only layer allowed to spawn processes
/// (AGENTS.md rule 1). The model picks a file by enum name (never a
/// path) and supplies a jq filter; the backend maps the name to the
/// real file, so queries cannot escape the sandbox. jq is read-only
/// by nature: it filters and prints, it cannot mutate the input.
/// `Process.run` invokes the binary directly (no shell), so filter
/// strings cannot inject shell commands. Output capping happens in
/// the backend.
class JqRunner {
  JqRunner({
    this.jqBinary = 'jq',
    this.timeout = const Duration(seconds: 10),
    JqProcessRunner? runner,
  }) : _runner = runner ?? _defaultRunner;

  /// The jq binary to invoke (on PATH, or an absolute path).
  final String jqBinary;

  /// Hard timeout for one jq run. On timeout the error is returned
  /// to the model; the orphaned process exits on its own (jq runs
  /// are short unless the filter itself recurses forever).
  final Duration timeout;

  final JqProcessRunner _runner;

  /// Runs [filter] over [file]. Returns output or a readable error;
  /// never throws for jq-level failures.
  Future<JqResult> run(String filter, File file) async {
    if (!await file.exists()) {
      return const JqResult(error: 'no data in that file yet');
    }
    try {
      final result = await _runner(
        jqBinary,
        [filter, file.path],
      ).timeout(timeout);
      if (result.exitCode != 0) {
        final stderr = result.stderr.trim();
        return JqResult(
          error: stderr.isEmpty
              ? 'jq exited with code ${result.exitCode}'
              : stderr,
        );
      }
      return JqResult(output: result.stdout);
    } on TimeoutException {
      return const JqResult(error: 'jq timed out');
    } on ProcessException catch (e) {
      return JqResult(error: 'jq is not available (${e.message})');
    }
  }
}

/// The outcome of a jq run: either [output] or [error].
class JqResult {
  const JqResult({this.output, this.error});

  final String? output;
  final String? error;
}

/// Spawns a process and captures its outcome. Injected so tests can
/// fake jq without depending on the binary.
typedef JqProcessRunner = Future<JqProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// A captured process outcome.
class JqProcessResult {
  const JqProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
}

Future<JqProcessResult> _defaultRunner(
  String executable,
  List<String> arguments,
) async {
  final result = await Process.run(
    executable,
    arguments,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  return JqProcessResult(
    exitCode: result.exitCode,
    stdout: result.stdout as String? ?? '',
    stderr: result.stderr as String? ?? '',
  );
}
