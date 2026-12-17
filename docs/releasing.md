# Releasing Sky

Releases are tag-driven: push a `v*` tag and `.github/workflows/release.yml`
verifies the project, builds all three artifacts in parallel, signs the
Android APK, and publishes a checksummed GitHub Release. Push/PR runs are
covered separately by `.github/workflows/ci.yml`.

## Cut a release

1. Bump `version` in `apps/sky_flutter/pubspec.yaml` (e.g. `0.2.0+2`). The tag
   must match the version before `+`; the build number is the Android
   `versionCode` and must increase on every release.
2. Move the relevant `CHANGELOG.md` entries from `## [Unreleased]` under a new
   `## [x.y.z] - YYYY-MM-DD` heading (Keep a Changelog format). The publish job
   extracts exactly that section as the release notes and appends a Downloads
   list. Fallback if the section is missing: `docs/release-notes-v<x.y.z>.md`,
   then GitHub's generated notes.
3. Run the gates: `just` (see `AGENTS.md`).
4. Commit, then tag and push:

   ```bash
   git tag v0.2.0
   git push origin master v0.2.0
   ```

5. Watch the Release workflow, then check the published release: three assets
   plus `SHA256SUMS`, and `sha256sum -c SHA256SUMS` passes on each asset.

## Artifacts

| Asset | Built on | Signing |
| --- | --- | --- |
| `Sky-<version>-android-arm64-v8a.apk` | `ubuntu-latest`, `--split-per-abi --target-platform android-arm64` | **Signed** (see below); `apksigner` verified in CI against the pinned cert |
| `Sky-<version>-linux-x86_64.AppImage` | `ubuntu-latest` via `scripts/package-linux-appimage.sh` | Unsigned by design |
| `Sky-<version>-windows-x64.zip` | `windows-latest`, contents of the Flutter Windows release bundle (`sky.exe` + DLLs/assets) | Unsigned by design |

Windows/Linux are intentionally unsigned: no code-signing certificates are
held, so SmartScreen/AV warnings are expected. Android is the only store-style
signature, and it is also the update key: an APK signed with any other key
cannot install over an existing Sky install.

## Android signing key

- Generated 2026-12-16; alias `sky`; certificate SHA-256 pinned as
  `ANDROID_CERT_SHA256` in `release.yml` (CI fails on mismatch):
  `F9:EC:B6:18:A3:94:3A:AA:17:9D:94:76:B1:D9:99:7F:6D:AF:B4:74:D5:B2:34:31:C1:80:F7:70:84:3C:49:87`.
- Primary copy: **Obelisk** entry "Sky Android Release Signing Key" - holds
  the keystore and passwords.
- Backup: `~/Documents/SkySigning/` (`sky-release.jks`, `README.txt`,
  `cert-sha256.txt`) - keep an encrypted offline copy as well; never commit
  the keystore or secret values to git.
- GitHub: environment `release-sky-android` secrets
  `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`,
  `ANDROID_KEY_PASSWORD`. The sign job runs in that environment.
- Losing this key = existing Android installs can never be updated in place.
  Rotating it means updating the Obelisk entry, the GitHub secrets **and**
  `ANDROID_CERT_SHA256` together - never generate a replacement key for a
  routine release.
