import 'dart:async';
import 'dart:ffi' as ffi;
import 'dart:io' show File;
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'jq_runner.dart';

/// Signature of the shim's entry points (scripts/jqffi/shim.c). The
/// shim does the whole jq run in C — jq's native API passes jv
/// structs by value (unions included), which FFI handles poorly — so
/// Dart only ever sees char* in, char* out.
typedef _RunC = ffi.Pointer<Utf8> Function(
  ffi.Pointer<Utf8> filter,
  ffi.Pointer<Utf8> json,
  ffi.Pointer<ffi.Pointer<Utf8>> err,
);
typedef _RunDart = ffi.Pointer<Utf8> Function(
  ffi.Pointer<Utf8>,
  ffi.Pointer<Utf8>,
  ffi.Pointer<ffi.Pointer<Utf8>>,
);
typedef _FreeC = ffi.Void Function(ffi.Pointer<ffi.Void>);
typedef _FreeDart = void Function(ffi.Pointer<ffi.Void>);

/// The outcome of one shim call, as sent back from the worker
/// isolate (plain strings — always sendable).
class _Outcome {
  const _Outcome({this.output, this.error});
  final String? output;
  final String? error;
}

/// A jq run request sent to the worker isolate.
class _Job {
  const _Job(this.port, this.libraryPath, this.filter, this.json);
  final SendPort port;
  final String libraryPath;
  final String filter;
  final String json;
}

/// Runs read-only jq queries through the bundled native library
/// (libjqffi.so) via dart:ffi — the Android path, where no jq binary
/// exists and app storage is mounted noexec so a bundled CLI could
/// never run. Desktop keeps [JqRunner] (Process.run on the system
/// jq); this class exists for platforms without a jq binary.
///
/// The library is built from jq + oniguruma + a small C shim,
/// statically linked into one self-contained .so (only libc/libm/
/// libdl needed) — see scripts/jqffi/build.sh. On Android it ships
/// in jniLibs and loads by soname; [libraryPath] overrides the lookup
/// (tests point it at the prebuilt Linux .so).
///
/// Each run executes in a disposable worker isolate so a slow filter
/// never freezes the UI, and [timeout] bounds the caller's wait.
///
/// Known limitation (documented, verified manually): [timeout]
/// returns 'jq timed out' to the caller, but isolate.kill() cannot
/// interrupt a thread executing native code — a truly runaway filter
/// (e.g. `def f: f; f`, an infinite loop in constant stack) leaves
/// its worker thread spinning until process exit. The UI stays
/// responsive and the model gets its error; the cost is one leaked
/// thread per runaway filter. The Process.run path ([JqRunner]) does
/// not have this limitation — another reason desktop keeps it.
class FfiJqRunner extends JqRunner {
  FfiJqRunner({
    String? libraryPath,
    super.timeout,
  }) : _libraryPath = libraryPath ?? 'libjqffi.so';

  /// Soname (Android) or absolute path (tests) of the shim library.
  final String _libraryPath;

  @override
  Future<JqResult> run(String filter, File file) async {
    if (!await file.exists()) {
      return const JqResult(error: 'no data in that file yet');
    }
    final String json;
    try {
      json = await file.readAsString();
    } catch (e) {
      return JqResult(error: 'cannot read that file: $e');
    }

    final port = ReceivePort();
    final isolate = await Isolate.spawn<_Job>(
      _workerEntry,
      _Job(port.sendPort, _libraryPath, filter, json),
    );
    final completer = Completer<_Outcome>();
    final sub = port.listen((m) {
      if (m is _Outcome && !completer.isCompleted) completer.complete(m);
    });
    _Outcome outcome;
    try {
      outcome = await completer.future.timeout(
        timeout,
        onTimeout: () {
          isolate.kill(priority: Isolate.immediate);
          return const _Outcome(error: 'jq timed out');
        },
      );
    } finally {
      sub.cancel();
      port.close();
      isolate.kill(priority: Isolate.immediate);
    }
    if (outcome.error != null) return JqResult(error: outcome.error);
    return JqResult(output: outcome.output);
  }
}

/// Worker isolate entry: opens the library locally (handles are not
/// sendable), runs the shim, sends the outcome back.
void _workerEntry(_Job job) {
  job.port.send(_runSync(job.libraryPath, job.filter, job.json));
}

_Outcome _runSync(String libraryPath, String filter, String json) {
  final ffi.DynamicLibrary lib;
  try {
    lib = ffi.DynamicLibrary.open(libraryPath);
  } on ArgumentError catch (e) {
    return _Outcome(error: 'jq library not loadable: ${e.message}');
  }
  final run = lib.lookupFunction<_RunC, _RunDart>('jqffi_run');
  final free = lib.lookupFunction<_FreeC, _FreeDart>('jqffi_free');

  final cFilter = filter.toNativeUtf8();
  final cJson = json.toNativeUtf8();
  final cErr = calloc<ffi.Pointer<Utf8>>();
  try {
    final out = run(cFilter, cJson, cErr);
    final errPtr = cErr.value;
    if (out == ffi.nullptr) {
      final message = errPtr == ffi.nullptr
          ? 'jq failed'
          : errPtr.toDartString();
      if (errPtr != ffi.nullptr) free(errPtr.cast<ffi.Void>());
      return _Outcome(error: message.trim());
    }
    final output = out.toDartString();
    free(out.cast<ffi.Void>());
    if (errPtr != ffi.nullptr) free(errPtr.cast<ffi.Void>());
    return _Outcome(output: output);
  } finally {
    calloc.free(cFilter);
    calloc.free(cJson);
    calloc.free(cErr);
  }
}
