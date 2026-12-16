#!/usr/bin/env bash
set -euo pipefail

# Package the Sky Flutter Linux release bundle as an x86_64 AppImage.
#
# Ubuntu/Debian build prerequisites (GitHub ubuntu-latest):
#   sudo apt-get update && sudo apt-get install -y \
#     clang cmake ninja-build pkg-config binutils \
#     libgtk-3-dev libsecret-1-dev libsqlite3-dev liblzma-dev libstdc++-12-dev
#
# The AppImage is built with pinned appimagetool and type2-runtime releases
# (both SHA-256 verified in this script). appimagetool is run with
# APPIMAGE_EXTRACT_AND_RUN=1 so no FUSE/libfuse2 is required on CI or the
# build host.

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$REPO_ROOT/apps/sky_flutter"
PACKAGING_DIR="$APP_DIR/linux/packaging"
BUNDLE_DIR="$APP_DIR/build/linux/x64/release/bundle"

APP_ID="io.github.sayantand938.sky"
APP_NAME="Sky"
APP_BINARY="sky"
DEFAULT_ARCH="x86_64"
APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}/appimagetool-${DEFAULT_ARCH}.AppImage"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"
RUNTIME_VERSION="20251108"
RUNTIME_URL="https://github.com/AppImage/type2-runtime/releases/download/${RUNTIME_VERSION}/runtime-${DEFAULT_ARCH}"
RUNTIME_SHA256="2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d"
TOOLS_CACHE_DIR="${SKY_APPIMAGE_TOOL_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/sky-appimage-tools}"

usage() {
  cat <<'EOF'
Usage: scripts/package-linux-appimage.sh [options]

Package apps/sky_flutter's Linux release bundle as an x86_64 AppImage.

Options:
  --version VERSION    Version string for the output filename
                       (default: version from apps/sky_flutter/pubspec.yaml,
                       build metadata after '+' stripped)
  --arch ARCH          Target architecture (only x86_64/amd64 supported;
                       default: x86_64)
  --output-dir DIR     Output directory (default: <repo>/dist; relative paths
                       are resolved from the repository root)
  --build              Run 'flutter build linux --release' before packaging
  --skip-build         Do not run flutter; fail if the release bundle is absent
  -h, --help           Show this help

By default an existing build/linux/x64/release/bundle is used as-is, and a
missing bundle is built with 'flutter build linux --release'.

Environment overrides: SKY_VERSION, SKY_ARCH, SKY_OUTPUT_DIR,
SKY_APPIMAGE_TOOL_CACHE.
EOF
}

die() {
  echo "error: $*" >&2
  exit 1
}

read_pubspec_version() {
  local version
  version="$(sed -n 's/^version:[[:space:]]*//p' "$APP_DIR/pubspec.yaml" | head -n 1 | tr -d '[:space:]')"
  [ -n "$version" ] || die "Could not read version from $APP_DIR/pubspec.yaml"
  printf '%s\n' "${version%%+*}"
}

download_pinned() {
  local label="$1" url="$2" expected_sha="$3" dest="$4"
  local partial
  mkdir -p "$(dirname -- "$dest")"
  if [ -f "$dest" ] && printf '%s  %s\n' "$expected_sha" "$dest" | sha256sum -c - >/dev/null 2>&1; then
    chmod 0755 "$dest"
    return 0
  fi

  rm -f "$dest"
  partial="${dest}.part.$$"
  echo "Downloading $label..." >&2
  if command -v curl >/dev/null 2>&1; then
    if ! curl -fsSL --retry 3 --retry-delay 2 -o "$partial" "$url"; then
      rm -f "$partial"
      die "Failed to download $url"
    fi
  elif command -v wget >/dev/null 2>&1; then
    if ! wget -q -O "$partial" "$url"; then
      rm -f "$partial"
      die "Failed to download $url"
    fi
  else
    die "curl or wget is required to download AppImage tooling"
  fi

  if ! printf '%s  %s\n' "$expected_sha" "$partial" | sha256sum -c - >&2; then
    rm -f "$partial"
    die "SHA-256 mismatch for downloaded $label"
  fi
  mv -f "$partial" "$dest"
  chmod 0755 "$dest"
}

ensure_appimagetool() {
  local tool="$TOOLS_CACHE_DIR/appimagetool-${APPIMAGETOOL_VERSION}-${DEFAULT_ARCH}.AppImage"
  download_pinned "appimagetool ${APPIMAGETOOL_VERSION} (${DEFAULT_ARCH})" "$APPIMAGETOOL_URL" "$APPIMAGETOOL_SHA256" "$tool"
  printf '%s\n' "$tool"
}

ensure_runtime() {
  local runtime="$TOOLS_CACHE_DIR/type2-runtime-${RUNTIME_VERSION}-${DEFAULT_ARCH}"
  download_pinned "AppImage type2-runtime ${RUNTIME_VERSION} (${DEFAULT_ARCH})" "$RUNTIME_URL" "$RUNTIME_SHA256" "$runtime"
  printf '%s\n' "$runtime"
}

# Libraries provided by the host desktop and/or the AppImage runtime that must
# not be bundled. This follows the linuxdeploy/AppImage excludelist for glibc,
# GCC, graphics/display and the GTK stack, plus standard base-system libraries.
is_excluded_lib() {
  local soname="$1"
  case "$soname" in
    ld-linux*.so*|linux-vdso.so*|libc.so.*|libm.so.*|libmvec.so.*|libdl.so.*|libpthread.so.*|librt.so.*|libresolv.so.*|libutil.so.*|libanl.so.*|libnss_*.so.*|libthread_db.so.*|libBrokenLocale.so.*|libcidn.so.*|libcrypt.so.*|libgcc_s.so.*|libstdc++.so.*)
      return 0 ;;
    libGL*.so*|libEGL*.so*|libOpenGL*.so*|libGLES*.so*|libGLX*.so*|libGLdispatch*.so*|libgbm*.so*|libdrm*.so*|libglapi*.so*|libvulkan*.so*)
      return 0 ;;
    libX*.so*|libxcb*.so*|libwayland-*.so*|libxkbcommon*.so*)
      return 0 ;;
    libgtk-3.so.*|libgdk-3.so.*|libatk*.so*|libatspi*.so*|libepoxy.so.*|libglib-2.0.so.*|libgobject-2.0.so.*|libgio-2.0.so.*|libgmodule-2.0.so.*|libgthread-2.0.so.*|libpango*.so*|libcairo*.so*|libgdk_pixbuf*.so*|libfontconfig.so.*|libfreetype.so.*|libharfbuzz.so.*|libfribidi.so.*|libthai.so.*|libdatrie.so.*|libpixman-1.so.*|libpng16.so.*|libgraphite2.so.*|libexpat.so.*|libbz2.so.*|libdbus-1.so.*|libmount.so.*|libblkid.so.*|libuuid.so.*|libsystemd.so.*|libffi.so.*|libselinux.so.*|libpcre*.so*|libcloudproviders*.so*|libglycin*.so*|libjson-glib*.so*|libxml2.so.*|libicu*.so*|libz.so.*|libzstd.so.*|libbrotli*.so.*|liblzma.so.*|liblz4.so.*|libcap.so.*|libgpg-error.so.*|libcrypto.so.*|libssl.so.*|libasound.so.*|libjack.so.*|libpipewire*.so*|libpulse*.so*|libusb-1.0.so.*|libudev.so.*|libnghttp2.so.*|libgnutls.so.*|libgssapi*.so.*|libkrb5*.so.*|libk5crypto.so.*|libkeyutils.so.*|libldap*.so.*|libsasl2.so.*)
      return 0 ;;
  esac
  return 1
}

extract_needed_sonames() {
  readelf -d --wide "$1" 2>/dev/null | sed -n 's/.*(NEEDED).*Shared library: \[\(.*\)\]/\1/p'
}

declare -A SCANNED_ELFS=()

bundle_deps_recursive() {
  local elf="$1"
  local real ldd_out soname lib_path dest line first

  real="$(readlink -f -- "$elf")"
  if [ -n "${SCANNED_ELFS[$real]:-}" ]; then
    return 0
  fi
  SCANNED_ELFS["$real"]=1

  if ! ldd_out="$(ldd "$elf" 2>&1)"; then
    case "$ldd_out" in
      *"not a dynamic executable"*|*"statically linked"*)
        return 0 ;;
      *)
        die "ldd failed for $elf: $ldd_out" ;;
    esac
  fi

  while IFS= read -r soname; do
    [ -n "$soname" ] || continue
    if is_excluded_lib "$soname"; then
      continue
    fi
    dest="$APPDIR/usr/bin/lib/$soname"
    if [ -e "$dest" ]; then
      continue
    fi

    lib_path=""
    while IFS= read -r line; do
      line="${line#"${line%%[![:space:]]*}"}"
      first="${line%%[[:space:]]*}"
      [ "$first" = "$soname" ] || continue
      case "$line" in
        *"=> not found"*)
          die "Missing shared library '$soname' needed by $elf. Install its runtime/development package on the build host and retry." ;;
        *"=> "*)
          lib_path="${line#*=> }"
          lib_path="${lib_path%% *}" ;;
      esac
      break
    done <<< "$ldd_out"

    if [ -z "$lib_path" ]; then
      lib_path="$(ldconfig -p 2>/dev/null | awk -v s="$soname" '$1 == s {print $NF; exit}')"
    fi
    if [ -z "$lib_path" ] || [ ! -f "$lib_path" ]; then
      die "Could not resolve shared library '$soname' needed by $elf"
    fi

    echo "Bundling runtime library: $soname" >&2
    install -m 0755 "$lib_path" "$dest"
    bundle_deps_recursive "$dest"
  done < <(extract_needed_sonames "$elf")
}

verify_bundle_libraries() {
  local elf libdir="$APPDIR/usr/bin/lib" status=0 out
  while IFS= read -r -d '' elf; do
    if ! out="$(LD_LIBRARY_PATH="$libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$elf" 2>&1)"; then
      case "$out" in
        *"not a dynamic executable"*|*"statically linked"*) continue ;;
      esac
      echo "error: ldd failed for $elf: $out" >&2
      status=1
      continue
    fi
    if printf '%s\n' "$out" | grep -q 'not found'; then
      echo "error: unresolved shared library in $elf:" >&2
      printf '%s\n' "$out" | grep 'not found' >&2
      status=1
    fi
  done < <(find "$APPDIR/usr/bin" -type f \( -name '*.so' -o -name '*.so.*' -o -name "$APP_BINARY" \) -print0)
  [ "$status" -eq 0 ] || die "AppDir has unresolved shared library dependencies"
}

VERSION="${SKY_VERSION:-}"
ARCH="${SKY_ARCH:-}"
OUTPUT_DIR="${SKY_OUTPUT_DIR:-}"
BUILD_MODE="auto"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --version)
      [ "$#" -ge 2 ] || die "--version requires a value"
      VERSION="$2"
      shift 2 ;;
    --version=*)
      VERSION="${1#*=}"
      shift ;;
    --arch)
      [ "$#" -ge 2 ] || die "--arch requires a value"
      ARCH="$2"
      shift 2 ;;
    --arch=*)
      ARCH="${1#*=}"
      shift ;;
    --output-dir)
      [ "$#" -ge 2 ] || die "--output-dir requires a value"
      OUTPUT_DIR="$2"
      shift 2 ;;
    --output-dir=*)
      OUTPUT_DIR="${1#*=}"
      shift ;;
    --build)
      BUILD_MODE="force"
      shift ;;
    --skip-build)
      BUILD_MODE="never"
      shift ;;
    -h|--help)
      usage
      exit 0 ;;
    --)
      shift
      break ;;
    *)
      die "Unknown argument: $1 (try --help)" ;;
  esac
done
[ "$#" -eq 0 ] || die "Unexpected positional arguments: $* (try --help)"

VERSION="${VERSION:-$(read_pubspec_version)}"
# Release tags are usually vX.Y.Z while asset names are Sky-X.Y.Z-...
if [[ "$VERSION" =~ ^v[0-9] ]]; then
  VERSION="${VERSION#v}"
fi
[ -n "$VERSION" ] || die "Version must not be empty"
[[ "$VERSION" =~ ^[0-9A-Za-z._+-]+$ ]] || die "Invalid version string: $VERSION"

ARCH="${ARCH:-$DEFAULT_ARCH}"
case "$ARCH" in
  x86_64|amd64)
    ARCH="x86_64" ;;
  *)
    die "Unsupported architecture '$ARCH': this packaging script supports x86_64 only" ;;
esac

OUTPUT_DIR="${OUTPUT_DIR:-$REPO_ROOT/dist}"
case "$OUTPUT_DIR" in
  /*) ;;
  *) OUTPUT_DIR="$REPO_ROOT/$OUTPUT_DIR" ;;
esac

for required in ldd readelf readlink sha256sum install find; do
  command -v "$required" >/dev/null 2>&1 || die "Required tool not found: $required"
done

if [ "$BUILD_MODE" = "force" ] || { [ "$BUILD_MODE" = "auto" ] && [ ! -x "$BUNDLE_DIR/$APP_BINARY" ]; }; then
  command -v flutter >/dev/null 2>&1 || die "flutter is required to build apps/sky_flutter"
  echo "Building Flutter Linux release bundle..." >&2
  (cd "$APP_DIR" && flutter build linux --release)
fi

[ -x "$BUNDLE_DIR/$APP_BINARY" ] || die "Missing Flutter release bundle at $BUNDLE_DIR (run 'flutter build linux --release' or omit --skip-build)"
[ -d "$BUNDLE_DIR/lib" ] || die "Flutter bundle is missing lib/: $BUNDLE_DIR"
[ -d "$BUNDLE_DIR/data" ] || die "Flutter bundle is missing data/: $BUNDLE_DIR"

for asset in \
  "$PACKAGING_DIR/AppRun" \
  "$PACKAGING_DIR/io.github.sayantand938.sky.desktop" \
  "$PACKAGING_DIR/icons/io.github.sayantand938.sky-256.png" \
  "$PACKAGING_DIR/icons/io.github.sayantand938.sky-512.png"; do
  [ -f "$asset" ] || die "Missing packaging asset: $asset"
done

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sky-appimage.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT
APPDIR="$WORK_DIR/AppDir"
OUTPUT_NAME="${APP_NAME}-${VERSION}-linux-${ARCH}.AppImage"

mkdir -p \
  "$APPDIR/usr/bin" \
  "$APPDIR/usr/share/applications" \
  "$APPDIR/usr/share/icons/hicolor/256x256/apps" \
  "$APPDIR/usr/share/icons/hicolor/512x512/apps"

# Keep the Flutter bundle layout intact: sky, lib/, and data/ must stay in the
# same directory because the engine resolves lib/ and data/ relative to the
# executable (/proc/self/exe).
cp -a "$BUNDLE_DIR/." "$APPDIR/usr/bin/"
chmod 0755 "$APPDIR/usr/bin/$APP_BINARY"

# The jni FFI plugin emits libdartjni.so on Linux with a build-host RUNPATH to
# libjvm.so, but Sky does not load it (no NEEDED edge, absent from
# NativeAssetsManifest.json). Drop it to avoid bundling libjvm or leaking the
# build machine's JDK path.
rm -f "$APPDIR/usr/bin/lib/libdartjni.so"

install -m 0755 "$PACKAGING_DIR/AppRun" "$APPDIR/AppRun"
install -m 0644 "$PACKAGING_DIR/io.github.sayantand938.sky.desktop" "$APPDIR/io.github.sayantand938.sky.desktop"
install -m 0644 "$PACKAGING_DIR/io.github.sayantand938.sky.desktop" "$APPDIR/usr/share/applications/io.github.sayantand938.sky.desktop"
install -m 0644 "$PACKAGING_DIR/icons/io.github.sayantand938.sky-512.png" "$APPDIR/$APP_ID.png"
ln -s "$APP_ID.png" "$APPDIR/.DirIcon"
install -m 0644 "$PACKAGING_DIR/icons/io.github.sayantand938.sky-256.png" "$APPDIR/usr/share/icons/hicolor/256x256/apps/$APP_ID.png"
install -m 0644 "$PACKAGING_DIR/icons/io.github.sayantand938.sky-512.png" "$APPDIR/usr/share/icons/hicolor/512x512/apps/$APP_ID.png"

# Copy only direct dependencies of the app/bundled plugins that are not
# supplied by a normal desktop (e.g. libsecret for flutter_secure_storage),
# recursing only into libraries we actually copy. System libraries stay on the
# host and are not scanned for unrelated transitive dependencies.
bundle_deps_recursive "$APPDIR/usr/bin/$APP_BINARY"
while IFS= read -r -d '' lib; do
  bundle_deps_recursive "$lib"
done < <(find "$APPDIR/usr/bin/lib" -type f \( -name '*.so' -o -name '*.so.*' \) -print0)

verify_bundle_libraries

APPIMAGETOOL="$(ensure_appimagetool)"
APPIMAGE_RUNTIME="$(ensure_runtime)"
BUILT_IMAGE="$WORK_DIR/$OUTPUT_NAME"
echo "Creating $OUTPUT_DIR/$OUTPUT_NAME ..." >&2
# APPIMAGE_EXTRACT_AND_RUN=1 makes appimagetool extract itself instead of using
# FUSE, which is unavailable on GitHub-hosted runners. --runtime-file pins the
# AppImage runtime instead of letting appimagetool fetch its "continuous" one.
APPIMAGE_EXTRACT_AND_RUN=1 ARCH="$ARCH" "$APPIMAGETOOL" --no-appstream --runtime-file "$APPIMAGE_RUNTIME" "$APPDIR" "$BUILT_IMAGE"

[ -s "$BUILT_IMAGE" ] || die "appimagetool did not produce an output file"
chmod 0755 "$BUILT_IMAGE"
mkdir -p "$OUTPUT_DIR"
mv -f "$BUILT_IMAGE" "$OUTPUT_DIR/$OUTPUT_NAME"
chmod 0755 "$OUTPUT_DIR/$OUTPUT_NAME"
echo "Built $OUTPUT_DIR/$OUTPUT_NAME"
