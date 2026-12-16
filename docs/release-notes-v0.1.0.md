# Sky v0.1.0

First public release of Sky: a local-first AI chat app with an embedded Dart
backend (`sky_core`), local SQLite history, tools, and a Flutter client.

## Downloads

- **Android (arm64-v8a only):** `Sky-0.1.0-android-arm64-v8a.apk`
  - Direct APK install; this release intentionally contains only the
    `arm64-v8a` native libraries (no x86_64/armeabi-v7a APK).
  - Package ID: `io.github.sayantand938.sky`
  - Enter your OpenCode Go API key in **Settings** after install. The
    `opencode` CLI fallback is not available inside the Android app.
  - The `pdftotext`-based PDF document reader is not bundled on Android.
- **Linux (x86_64):** `Sky-0.1.0-linux-x86_64.AppImage`
  - Make it executable: `chmod +x Sky-0.1.0-linux-x86_64.AppImage`
  - Run it directly (requires FUSE 2 on some distributions) or use
    `./Sky-0.1.0-linux-x86_64.AppImage --appimage-extract-and-run`.
  - Enter an OpenCode Go API key in **Settings** (or rely on
    `OPENCODE_API_KEY` / the local `opencode auth export` login on desktop).

## Checksums and signatures

`SHA256SUMS` lists both release files. Verify the download first:

```bash
sha256sum -c SHA256SUMS
```

`SHA256SUMS` is signed with keyless Sigstore/cosign from this repository's
GitHub Actions release workflow. The signature bundle is
`SHA256SUMS.bundle`:

```bash
cosign verify-blob \
  --bundle SHA256SUMS.bundle \
  --certificate-identity-regexp '^https://github\.com/Sayantand938/sky/\.github/workflows/release\.yml@refs/tags/v0\.1\.0$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  SHA256SUMS
```

Android APK signing certificate SHA-256:

```text
F9:EC:B6:18:A3:94:3A:AA:17:9D:94:76:B1:D9:99:7F:6D:AF:B4:74:D5:B2:34:31:C1:80:F7:70:84:3C:49:87
```

Verify the APK certificate with Android build-tools:

```bash
apksigner verify --verbose --print-certs Sky-0.1.0-android-arm64-v8a.apk
```

## Notes

- Sessions are local; chat history and settings stay on the device.
- The app has no cloud sync. OpenCode Go requests go directly from the embedded
  core to the configured inference endpoint.
- Android direct-APK updates require a build signed with the same release key.
