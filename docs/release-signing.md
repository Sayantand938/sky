# Sky release signing

This document records public release-signing details for Sky. No private key
material belongs in this repository.

## Release identities

| Platform | Signing status | Private-key location |
|---|---|---|
| Android direct APK (`arm64-v8a`) | Signed with the Sky Android release keystore | GitHub environment `release-sky-android` secrets + encrypted offline backup |
| Linux x86_64 AppImage | Unsigned | No signing key |

Only the Android APK is signed. Linux release files are published with
`SHA256SUMS` (checksums, not a signature).

### Android

- Package ID: `io.github.sayantand938.sky`
- Certificate SHA-256: `F9:EC:B6:18:A3:94:3A:AA:17:9D:94:76:B1:D9:99:7F:6D:AF:B4:74:D5:B2:34:31:C1:80:F7:70:84:3C:49:87`
- Keystore file: `sky-release.jks`, PKCS12, RSA 4096, validity 10000 days.
- Obelisk stores the signing-key entry and encrypted `.jks` attachment for the
  owner; the release workflow reads the GitHub environment secrets:
  - `ANDROID_KEYSTORE_BASE64`
  - `ANDROID_KEYSTORE_PASSWORD`
  - `ANDROID_KEY_ALIAS`
  - `ANDROID_KEY_PASSWORD`
- The `release-sky-android` environment requires a reviewer and only allows
  deployments from `v*` tags.
- The workflow verifies the signed APK certificate against the pinned
  SHA-256 above before publishing. A release with a different certificate fails.

The private key must not be lost: Android direct-APK updates must be signed with
the same key. Keep an encrypted offline backup of the keystore and password
outside Obelisk and GitHub.

### Linux

The Linux AppImage is not signed. `SHA256SUMS` lists both the APK and AppImage
checksums for integrity checking only. No Linux signing key or signing
environment exists.

## Release process

1. Bump `version` in `apps/sky_flutter/pubspec.yaml` and optionally add
   `docs/release-notes-v<version>.md`.
2. Commit and push `master`.
3. Push a matching tag, e.g. `git tag v1.0.0 && git push origin v1.0.0`.
4. The `Release` workflow runs tests, builds the unsigned Android arm64 APK and
   Linux AppImage, then signs the APK in the
   `release-sky-android` environment (no reviewer approval required).
5. The publish job creates the GitHub Release with:
   - `Sky-<version>-android-arm64-v8a.apk` (signed)
   - `Sky-<version>-linux-x86_64.AppImage` (unsigned)
   - `Sky-<version>-windows-x64.zip` (unsigned)
   - `SHA256SUMS`

If the release job fails after distribution, fix forward with a new patch
version/tag rather than replacing published assets.

## Recovery and incident notes

- **Android keystore lost:** existing installs cannot be updated with a new
  package identity key in the direct-APK channel. Restore from the encrypted
  offline backup.
- **Android keystore compromised:** treat it as a signing incident; rotate the
  package signing key with a documented migration plan and remove old GitHub
  environment secrets.
- **Workflow or GitHub account compromised:** revoke GitHub sessions/tokens,
  rotate the Android keystore and environment secrets, and audit release
  workflow/tag rules.
- **Environment secrets:** only the protected `release-sky-android` environment
  holds Android key material in CI; build jobs never receive signing secrets.
