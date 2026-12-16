# Sky release signing

This document records public release-signing details for Sky. No private key
material belongs in this repository.

## Release identities

| Platform | Signing identity | Private-key location |
|---|---|---|
| Android direct APK (`arm64-v8a`) | RSA 4096 PKCS12 release keystore, alias `sky` | GitHub environment `release-sky-android` secrets + encrypted offline backup |
| Linux x86_64 AppImage | No long-lived key; `SHA256SUMS` signed keylessly with Sigstore/cosign via GitHub Actions OIDC | None |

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

The AppImage and Android APK are listed in `SHA256SUMS`. The release workflow
signs `SHA256SUMS` using cosign keyless signing (GitHub Actions OIDC) and
uploads `SHA256SUMS.bundle`. There is no long-lived Linux private key.

Verify the signature against the release tag workflow identity:

```bash
cosign verify-blob \
  --bundle SHA256SUMS.bundle \
  --certificate-identity-regexp '^https://github\.com/Sayantand938/sky/\.github/workflows/release\.yml@refs/tags/v.*$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  SHA256SUMS
```

The `release-sky-linux` GitHub environment requires a reviewer and restricts
deployments to `v*` tags.

## Release process

1. Bump `version` in `apps/sky_flutter/pubspec.yaml` and update release notes.
2. Commit and push `master`.
3. Push a matching tag, e.g. `git tag v0.1.0 && git push origin v0.1.0`.
4. The `Release` workflow runs tests, builds the Linux AppImage and unsigned
   Android arm64 APK, then waits for approval on:
   - `release-sky-android` (sign APK)
   - `release-sky-linux` (sign checksums keylessly)
5. Approve both deployments. The publish job creates the GitHub Release with:
   - `Sky-<version>-android-arm64-v8a.apk`
   - `Sky-<version>-linux-x86_64.AppImage`
   - `SHA256SUMS`
   - `SHA256SUMS.bundle`

If the release job fails after distribution, fix forward with a new patch
version/tag rather than replacing published assets.

## Recovery and incident notes

- **Android keystore lost:** existing installs cannot be updated with a new
  package identity key in the direct-APK channel. Restore from the encrypted
  offline backup. Losing the key means planning a migration/new package ID.
- **Android keystore compromised:** treat it as a signing incident; rotate the
  package signing key with a documented migration plan and remove old GitHub
  environment secrets.
- **Workflow or GitHub account compromised:** revoke GitHub sessions/tokens,
  rotate the Android keystore and environment secrets, revoke the Apple-style
  identity if any, and audit release workflow/tag rules. Keyless Linux
  signatures are tied to the workflow identity and transparency log.
- **Environment secrets:** only the protected environments hold Android key
  material in CI; build jobs never receive signing secrets.
