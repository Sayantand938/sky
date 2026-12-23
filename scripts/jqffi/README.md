# jqffi — bundled jq for Android via dart:ffi

Sky's `jq_query` tool runs read-only jq filters over the app's JSON
tracking files. On desktop that shells out to the system `jq`
binary (`JqRunner`). Android has no jq binary and mounts app storage
`noexec`, so a bundled CLI could never run there — instead this
directory builds **libjqffi.so**, a self-contained shared library
(jq + oniguruma + `shim.c`, statically linked; only libc/libm/libdl
needed) that Dart calls through `FfiJqRunner` (dart:ffi).

## Why a C shim

jq's native API passes `jv` structs **by value** (unions included) —
fragile from FFI. `shim.c` runs the whole query loop in C and exposes
only `char*` functions:

```c
char *jqffi_run(const char *filter, const char *json, char **err);
void  jqffi_free(void *p);
```

Ownership rules baked into the shim (from jq's own sources):
the error callback must `jv_free` its jv; `jv_dump_string` consumes
its argument; `jv_invalid_has_msg`/`jv_invalid_get_msg` consume
theirs; `jq_compile` returns 1 on success (NOT an error count).

## Files

| Path | What |
|---|---|
| `shim.c` | The C shim (source of truth) |
| `build.sh` | Reproducible build for both targets |
| `prebuilt/libjqffi-linux-x64.so` | Linux x86_64 build — used by `packages/sky_core/test/jq_ffi_runner_test.dart` |
| `../../android/app/src/main/jniLibs/arm64-v8a/libjqffi.so` | Android arm64 (API 24+) build — packaged into the APK automatically |

Both prebuilt binaries are committed so app builds and tests need no
NDK. Rebuild only when upgrading jq or the shim:

```sh
scripts/jqffi/build.sh all     # or: android | linux
```

Requires the jq 1.8.1 release tarball (downloaded automatically), an
Android NDK (path overridable via `ANDROID_NDK_ROOT`), and autotools.

## Licensing

jq is MIT licensed, oniguruma is BSD-2-Clause — both permit static
linking and redistribution (see COPYING in the jq tarball). The shim
is part of this project.

## Known limitation

`FfiJqRunner`'s timeout returns an error to the caller, but
`isolate.kill()` cannot interrupt a thread inside native code — a
truly runaway filter leaves its worker thread spinning until process
exit (UI stays responsive). Desktop keeps the Process.run path,
which does not have this limitation. See the `FfiJqRunner` doc
comment.

## Portability note (prebuilt linux .so)

The committed `prebuilt/libjqffi-linux-x64.so` is built on the owner's
machine and links against its glibc (2.44 at build time). Hosts with an
older glibc (e.g. Ubuntu CI runners) cannot load it — the FFI tests
skip themselves there ("prebuilt libjqffi not loadable on this host").
On such machines, rebuild with `scripts/jqffi/build.sh linux` (or build
inside an older-glibc container for a broadly compatible prebuilt).
The Android `libjqffi.so` is unaffected (Bionic, built with the NDK).
