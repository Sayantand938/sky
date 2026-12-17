# Changelog

All notable changes to Sky are documented here, following
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). A release is cut by
moving the relevant entries under a `## [x.y.z] - YYYY-MM-DD` heading; the
release workflow extracts that section as the GitHub Release notes.
See `docs/releasing.md`.

## [Unreleased]

## [1.0.0] - 2026-12-17

First public release of Sky: a local-first AI chat app with an embedded Dart
backend (`sky_core`), local SQLite history, tools, and a Flutter client.
Sessions are local; chat history and settings stay on the device. There is
no cloud sync: OpenCode Go requests go directly from the embedded core to
the configured inference endpoint.

### Added

- Model choice in Settings: switch chat between DeepSeek V4.1 Flash 1214
  (the default, high reasoning effort) and Muse Ember 1.1 (xhigh effort) in
  both the Flutter app and the web app. The choice is saved as a backend
  setting and applies to new messages.
- Example prompts on the empty chat screen (spending by category, money
  summary, what Sky can track) so first-run users see what Sky does, plus a
  `/new` hint caption.
- Expense tracking now infers obvious categories (Food, Travel, Salary) when
  you log an expense without naming one, instead of leaving it as
  Uncategorized.
- Windows x64 app: unsigned `Sky-1.0.0-windows-x64.zip` (unzip and run
  `sky.exe`) - third release artifact alongside the signed Android arm64 APK
  and the Linux AppImage.
- Release pipeline (`.github/workflows/release.yml`): tag-triggered verify,
  signed Android APK, Linux AppImage, Windows zip, and a checksummed GitHub
  Release (`SHA256SUMS`; verify with `sha256sum -c SHA256SUMS`). Push/PR CI
  (`.github/workflows/ci.yml`) covers every change before tagging.

### Fixed

- Composer validation error clears as soon as you type; you can draft the
  next message while a reply is streaming; the composer autofocuses and
  refocuses after replies; the send button dims while the composer is empty.
- Header message count includes the message being sent.
- Wide Markdown tables now size their columns to the content and scroll
  sideways, and tables can be scrolled with a mouse drag, as on the web.

### Downloads

- **Android (arm64-v8a only):** `Sky-1.0.0-android-arm64-v8a.apk` - direct APK
  install (no x86_64/armeabi-v7a APK in this release), package ID
  `io.github.sayantand938.sky`. Enter your OpenCode Go API key in **Settings**
  after install; the `opencode` CLI fallback is not available inside the
  Android app, and the `pdftotext`-based PDF document reader is not bundled
  on Android. Direct-APK updates must be signed with the same release key;
  verify with `apksigner verify --verbose --print-certs Sky-1.0.0-android-arm64-v8a.apk`.
  Signing certificate SHA-256:
  `F9:EC:B6:18:A3:94:3A:AA:17:9D:94:76:B1:D9:99:7F:6D:AF:B4:74:D5:B2:34:31:C1:80:F7:70:84:3C:49:87`.
- **Linux (x86_64):** `Sky-1.0.0-linux-x86_64.AppImage` - make executable with
  `chmod +x Sky-1.0.0-linux-x86_64.AppImage`, or run with
  `--appimage-extract-and-run` if FUSE 2 is not installed. Enter an OpenCode
  Go API key in **Settings** (desktop can also use `OPENCODE_API_KEY` / the
  local `opencode` login).
- **Windows (x64):** `Sky-1.0.0-windows-x64.zip` - unzip and run `sky.exe`.
  Unsigned by design, as is the Linux AppImage; SmartScreen/AV warnings are
  expected. Only the Android APK is signed, with the release key above.

The database schema stays at v5 and the model choice is stored in the
existing settings table, so existing data carries over unchanged.
