#!/usr/bin/env bash
# Builds libjqffi.so (jq + oniguruma + shim.c, statically linked into
# one self-contained shared library) for Android arm64 and/or Linux
# x86_64. Requires: jq 1.8.1 release tarball, Android NDK (for the
# Android target), autotools + a C compiler.
#
# Usage:
#   scripts/jqffi/build.sh android   # -> android/app/src/main/jniLibs/arm64-v8a/libjqffi.so
#   scripts/jqffi/build.sh linux     # -> scripts/jqffi/prebuilt/libjqffi-linux-x64.so
#   scripts/jqffi/build.sh all
#
# The Android .so is committed so app builds need no NDK; re-run this
# script only when upgrading jq or the shim. jq is MIT licensed,
# oniguruma BSD-2 (see jq-1.8.1/COPYING in the tarball).
set -euo pipefail

JQ_VERSION=1.8.1
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="${TMPDIR:-/tmp}/jqffi-build"
NDK="${ANDROID_NDK_ROOT:-$HOME/Android/Sdk/ndk/28.2.13676358}"
TC="$NDK/toolchains/llvm/prebuilt/linux-x86_64"
API=24 # matches flutter.minSdkVersion

fetch() {
  mkdir -p "$WORK"
  if [ ! -f "$WORK/jq-$JQ_VERSION.tar.gz" ]; then
    curl -sL -o "$WORK/jq-$JQ_VERSION.tar.gz" \
      "https://github.com/jqlang/jq/releases/download/jq-$JQ_VERSION/jq-$JQ_VERSION.tar.gz"
  fi
}

# Configures, builds static libjq.a + libonig.a, links the shim into
# one shared library. $1 = source dir, rest = extra configure flags.
build_tree() {
  local src="$1"; shift
  rm -rf "$src"
  mkdir -p "$src"
  tar xzf "$WORK/jq-$JQ_VERSION.tar.gz" -C "$src" --strip-components=1
  ( cd "$src" && ./configure --enable-static --disable-shared \
      --with-oniguruma=builtin CFLAGS="-fPIC -O2" "$@" > configure.log 2>&1 )
  ( cd "$src" && make -j"$(nproc)" > make.log 2>&1 )
}

link_shim() {
  local src="$1" out="$2"; shift 2
  mkdir -p "$(dirname "$out")"
  # Static-only libtool builds place libjq.a in the top-level .libs/
  # (shared builds use src/.libs/) — accept either.
  local libjq_a="$src/.libs/libjq.a"
  [ -f "$libjq_a" ] || libjq_a="$src/src/.libs/libjq.a"
  "$@" -shared -fPIC -O2 -I "$src/src" \
    "$ROOT/scripts/jqffi/shim.c" \
    "$libjq_a" \
    "$src/vendor/oniguruma/src/.libs/libonig.a" \
    -lm -ldl -o "$out"
}

build_android() {
  fetch
  local src="$WORK/android"
  export CC="$TC/bin/aarch64-linux-android$API-clang"
  export CXX="$TC/bin/aarch64-linux-android$API-clang++"
  export AR="$TC/bin/llvm-ar" RANLIB="$TC/bin/llvm-ranlib"
  export STRIP="$TC/bin/llvm-strip"
  build_tree "$src" --host=aarch64-linux-android
  link_shim "$src" "$ROOT/android/app/src/main/jniLibs/arm64-v8a/libjqffi.so" "$CC"
  "$STRIP" "$ROOT/android/app/src/main/jniLibs/arm64-v8a/libjqffi.so"
  echo "built: android/app/src/main/jniLibs/arm64-v8a/libjqffi.so"
}

build_linux() {
  fetch
  local src="$WORK/linux"
  unset CC CXX AR RANLIB STRIP
  build_tree "$src"
  link_shim "$src" "$ROOT/scripts/jqffi/prebuilt/libjqffi-linux-x64.so" gcc
  strip "$ROOT/scripts/jqffi/prebuilt/libjqffi-linux-x64.so"
  echo "built: scripts/jqffi/prebuilt/libjqffi-linux-x64.so"
}

case "${1:-all}" in
  android) build_android ;;
  linux)   build_linux ;;
  all)     build_android; build_linux ;;
  *) echo "usage: $0 [android|linux|all]" >&2; exit 2 ;;
esac
